# frozen_string_literal: true

require_relative "../test_helper"

# Declaração: opções da DSL, erros na carga da classe e API da instância
describe Params::Schema do

  def declare(&block)
    Class.new(Params::Schema, &block)
  end

  def assert_declaration_error(pattern, &block)
    error = _(-> { declare(&block) }).must_raise ArgumentError
    _(error.message).must_match pattern
  end


  describe "macros" do
    it "param is optional by default and accepts required:" do
      schema = declare do
        param :a, :string
        param :b, :string, required: true
      end

      _(schema.parse({}).errors.details).must_equal({ b: [{ error: :missing }] })
    end

    it "required and optional don't accept required:" do
      assert_declaration_error(/param :a: use `param` to pass required:/) { required :a, :string, required: true }
      assert_declaration_error(/param :a: use `param` to pass required:/) { optional :a, :string, required: false }
    end

    it "accepts the param name as a string" do
      _(declare { optional "a", :string }.parse(a: "x").to_h).must_equal({ a: "x" })
    end

    it "param_names returns the names in declaration order" do
      schema = declare do
        required :b, :string
        optional :a, :string
      end

      _(schema.param_names).must_equal [:b, :a]
    end
  end


  describe "errors when the class loads" do
    it "unknown type" do
      assert_declaration_error(/unknown type :text/) { optional :a, :text }
      assert_declaration_error(/unknown type :text/) { optional :a, :array, of: :text }
    end

    it "unknown option" do
      assert_declaration_error(/Unknown validator: 'NulableValidator'/) { optional :a, :string, nulable: true }
    end

    it ":hash without exactly one of block and schema:" do
      other = declare { optional :b, :string }

      assert_declaration_error(/param :a: a :hash needs either a block or schema:/) { optional :a, :hash }
      assert_declaration_error(/a :hash needs either a block or schema:/) do
        optional(:a, :hash, schema: other) { optional :c, :string }
      end
    end

    it ":array without exactly one of block, schema: and of:" do
      other = declare { optional :b, :string }

      assert_declaration_error(/an :array needs exactly one of/) { optional :a, :array }
      assert_declaration_error(/an :array needs exactly one of/) { optional :a, :array, of: :string, schema: other }
      assert_declaration_error(/an :array needs exactly one of/) do
        optional(:a, :array, of: :string) { optional :c, :string }
      end
    end

    it "of: with a structural type" do
      assert_declaration_error(/of: must be a scalar type/) { optional :a, :array, of: :array }
      assert_declaration_error(/of: must be a scalar type/) { optional :a, :array, of: :hash }
    end

    it "of: and each: outside :array, and each: without of:" do
      assert_declaration_error(/of: can't be used with :string/) { optional :a, :string, of: :string }
      assert_declaration_error(/each: can't be used with :string/) { optional :a, :string, each: { presence: true } }
      assert_declaration_error(/of: can't be used with :hash/) do
        optional(:a, :hash, of: :string) { optional :b, :string }
      end
      assert_declaration_error(/each: needs of:/) do
        optional(:a, :array, each: { presence: true }) { optional :b, :string }
      end
    end

    it "a block or schema: on a scalar" do
      other = declare { optional :b, :string }

      assert_declaration_error(/a block is only for :array and :hash/) do
        optional(:a, :string) { optional :b, :string }
      end
      assert_declaration_error(/schema: can't be used with :string/) { optional :a, :string, schema: other }
    end

    it "schema: with something that isn't a schema" do
      [String, Params::Schema, "PersonParams"].each do |not_a_schema|
        assert_declaration_error(/schema: must be a Params::Schema subclass/) do
          optional :a, :hash, schema: not_a_schema
        end
      end
    end

    it "null: together with allow_nil:" do
      assert_declaration_error(/either null: or allow_nil:/) { optional :a, :string, null: true, allow_nil: true }
    end

    it "required: in an unknown form" do
      [:symbol, nil, "yes", {}, { when: -> { true } }].each do |invalid|
        assert_declaration_error(/param :a: required:/) { param :a, :string, required: invalid }
      end
    end

    it "conditions of required: that aren't a symbol, a lambda or a list of them" do
      ["x", nil, true, [], ["x"], [:symbol, nil]].each do |invalid|
        assert_declaration_error(/required: if: must be a symbol/) { param :a, :string, required: { if: invalid } }
        assert_declaration_error(/required: unless: must be a symbol/) do
          param :a, :string, required: { if: :symbol, unless: invalid }
        end
      end
    end

    it "in: together with inclusion:" do
      assert_declaration_error(/param :a: use either in: or inclusion:/) do
        optional :a, :string, in: ["x"], inclusion: { in: ["y"] }
      end
      assert_declaration_error(/param :a: use either in: or inclusion:/) do
        optional :a, :array, of: :string, each: { in: ["x"], inclusion: ["y"] }
      end
    end

    it "options that would be silently ignored" do
      { on: :create, except_on: :create, strict: true }.each do |option, value|
        pattern = /unsupported options: #{option.inspect}/

        assert_declaration_error(pattern) { optional :a, :string, presence: true, option => value }
        assert_declaration_error(pattern) { optional :a, :string, presence: { option => value } }
        assert_declaration_error(pattern) { validates :a, presence: true, option => value }
      end

      assert_declaration_error(/unsupported options: :on/) { validate :check, on: :create }
      assert_declaration_error(/unsupported options: :strict/) { validates! :a, presence: true }
    end

    it "conditions of validators that aren't a symbol, a lambda or a list of them" do
      ["x", nil, true, [], ["x"], [:symbol, nil]].product([:if, :unless]).each do |invalid, key|
        pattern = /#{key}: must be a symbol, a lambda or a list of them/

        assert_declaration_error(pattern) { optional :a, :string, presence: true, key => invalid }
        assert_declaration_error(pattern) { optional :a, :string, presence: { key => invalid } }
        assert_declaration_error(pattern) { optional :a, :array, of: :string, each: { presence: true, key => invalid } }
        assert_declaration_error(pattern) { validates :a, presence: true, key => invalid }
        assert_declaration_error(pattern) { validate :check, key => invalid }
      end
    end

    it "accepts the valid conditions of validators" do
      [:check?, -> { true }, [:check?, -> { true }]].each do |valid|
        schema = declare do
          optional :a, :string, presence: true, if: valid
          validates :a, length: { maximum: 1 }, unless: valid

          def check? = true
        end

        _(schema.parse(a: "  ").errors.details).must_equal({ a: [{ error: :blank }] })
      end
    end

    # XXX: o Rails leria um atributo `a_confirmation` sempre nulo, e a validação passaria em silêncio
    it "confirmation:" do
      pattern = /confirmation: isn't supported/

      assert_declaration_error(pattern) { optional :a, :string, confirmation: true }
      assert_declaration_error(pattern) { optional :a, :array, of: :string, each: { confirmation: true } }
      assert_declaration_error(pattern) { validates :a, confirmation: { case_sensitive: false } }
      assert_declaration_error(pattern) { validates_confirmation_of :a, :b }
    end

    it "keeps capturing correctly after a failed declaration" do
      schema = declare { optional :a, :string }
      _(-> { schema.optional :b, :string, nulable: true }).must_raise ArgumentError
      schema.validates :a, presence: true

      _(schema.param_names).must_equal [:a]
      _(schema.parse({}).errors.details).must_equal({ a: [{ error: :blank }] })
    end
  end


  describe "short forms" do
    it "accepts the number limits directly, several at once" do
      schema = declare { optional :a, :integer, greater_than: 0, less_than_or_equal_to: 10 }

      _(schema.parse(a: 5).valid?).must_equal true
      _(schema.parse(a: 0).errors.details).must_equal({ a: [{ error: :greater_than, value: 0, count: 0 }] })
      _(schema.parse(a: 11).errors.details)
        .must_equal({ a: [{ error: :less_than_or_equal_to, value: 11, count: 10 }] })
    end

    it "accepts the other two limits" do
      schema = declare { optional :a, :decimal, greater_than_or_equal_to: 1, less_than: 2 }

      _(schema.parse(a: 1).valid?).must_equal true
      _(schema.parse(a: "0.9").errors.of_kind?(:a, :greater_than_or_equal_to)).must_equal true
      _(schema.parse(a: 2).errors.of_kind?(:a, :less_than)).must_equal true
    end

    it "merges the limits with numericality:" do
      with_hash = declare { optional :a, :integer, greater_than: 0, numericality: { odd: true } }
      with_true = declare { optional :a, :integer, greater_than: 0, numericality: true }

      _(with_hash.parse(a: 3).valid?).must_equal true
      _(with_hash.parse(a: 2).errors.of_kind?(:a, :odd)).must_equal true
      _(with_hash.parse(a: -1).errors.of_kind?(:a, :greater_than)).must_equal true
      _(with_true.parse(a: 0).errors.of_kind?(:a, :greater_than)).must_equal true
    end

    it "in: becomes inclusion:, like the full form" do
      [
        declare { optional :a, :string, in: %w[x y] },
        declare { optional :a, :string, inclusion: { in: %w[x y] } },
        declare { optional :a, :string, inclusion: %w[x y] },
      ].each do |schema|
        _(schema.parse(a: "x").valid?).must_equal true
        _(schema.parse(a: "z").errors.details).must_equal({ a: [{ error: :inclusion, value: "z" }] })
      end
    end

    it "in: [true] works on a boolean" do
      schema = declare { required :accepted, :boolean, in: [true] }

      _(schema.parse(accepted: "1").to_h).must_equal({ accepted: true })
      _(schema.parse(accepted: false).errors.details).must_equal({ accepted: [{ error: :inclusion, value: false }] })
    end
  end


  describe "readers" do
    it "each param gets one" do
      schema = declare do
        optional :type, :string
        validate { |params| errors.add(:type, :custom) if type == "x" && params.type == "x" }
      end

      _(schema.parse(type: "x").errors.details).must_equal({ type: [{ error: :custom }] })
      _(schema.parse(type: "x").type).must_equal "x"
    end

    it "a param named like an existing method is read with self[:name]" do
      schema = declare do
        optional :format, :string
        optional :errors, :string
        validate { errors.add(:format, :custom) if self[:format] == "pdf" }
      end

      parsed = schema.parse(format: "pdf", errors: "none")

      _(parsed.errors.details).must_equal({ format: [{ error: :custom }] })
      _(parsed[:format]).must_equal "pdf"
      _(parsed["errors"]).must_equal "none"
      _(parsed.to_h).must_equal({ format: "pdf", errors: "none" })
    end
  end


  describe "instance API" do
    # XXX: qualquer outro método, mesmo privado, deixaria sem leitor um parâmetro com o mesmo nome
    it "has only the documented methods, besides the ones from Rails" do
      rails = Class.new { include ActiveModel::Validations }
      own_methods = ->(klass) { klass.instance_methods(false) + klass.private_instance_methods(false) }

      _((own_methods.call(Params::Schema) - own_methods.call(rails)).sort).must_equal(
        %i[[] failed? initialize key? read_attribute_for_validation to_h valid? validate]
      )
    end

    # XXX: a instância nunca teria sido validada, e responderia `valid?` com true
    it "new can't be called from outside" do
      schema = declare { required :a, :string }

      _(-> { schema.new({}) }).must_raise NoMethodError
      _(-> { Params::Schema.new({}) }).must_raise NoMethodError
    end

    it "valid?, invalid? and validate only answer, keeping the errors" do
      invalid = declare { required :a, :string }.parse({})
      valid = declare { optional :a, :string }.parse({})

      2.times do
        _(invalid.valid?).must_equal false
        _(invalid.validate).must_equal false
        _(invalid.invalid?).must_equal true
        _(invalid.errors.details).must_equal({ a: [{ error: :missing }] })
      end

      _([valid.valid?, valid.validate, valid.invalid?]).must_equal [true, true, false]
    end

    it "key? tells whether the param was sent" do
      parsed = declare do
        optional :a, :string, null: true
        optional :b, :string
        optional :c, :integer
      end.parse("a" => nil, "c" => "x", "unknown" => 1)

      _(parsed.key?(:a)).must_equal true
      _(parsed.key?("a")).must_equal true
      _(parsed.key?(:b)).must_equal false
      _(parsed.key?(:c)).must_equal true
      _(parsed.key?(:unknown)).must_equal false
    end

    it "failed? considers nested errors, but not similar names" do
      parsed = declare do
        optional :row, :hash do
          required :id, :integer
        end
        optional :rows, :array, of: :integer
        optional :row_ids, :integer
      end.parse(row: {}, rows: [1, "x"], row_ids: 1)

      _(parsed.errors.attribute_names).must_equal [:"row.id", :"rows[1]"]
      _(parsed.failed?(:row)).must_equal true
      _(parsed.failed?("rows")).must_equal true
      _(parsed.failed?(:"rows[1]")).must_equal true
      _(parsed.failed?(:row_ids)).must_equal false
      _(parsed.failed?(:id)).must_equal false
    end

    it "read_attribute_for_validation returns nil for what isn't a param" do
      parsed = declare { optional :roles, :array, of: :string }.parse(roles: ["a"])

      _(parsed.read_attribute_for_validation(:roles)).must_equal ["a"]
      _(parsed.read_attribute_for_validation(:"roles[0]")).must_be_nil
    end

    it "changing the result of to_h doesn't change the parsed params" do
      parsed = declare { optional :a, :string }.parse(a: "x")
      parsed.to_h.delete(:a)

      _(parsed.to_h).must_equal({ a: "x" })
    end

    # XXX: as mensagens usam o nome da classe, que uma classe anônima não tem
    it "builds error messages in anonymous classes" do
      schema = declare do
        optional :a, :string, presence: true
        optional :rows, :array do
          optional :b, :string, presence: true
        end
      end

      messages = schema.parse(a: " ", rows: [{ b: " " }]).errors.full_messages

      _(messages.size).must_equal 2
      _(schema.model_name.to_s).must_equal "Params"
    end
  end

end
