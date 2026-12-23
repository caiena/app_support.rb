# frozen_string_literal: true

require_relative "test_helper"

# Validação e execução. A declaração de parâmetros está em test/action/params_test.rb
describe Actions::Action do

  def declare(parent = Actions::Action, &block)
    Class.new(parent, &block)
  end

  let(:divide) do
    declare do
      params do
        required :total, :integer
        required :by, :integer
        optional :password, :string
      end

      validate :check_by, if: :by

      def run
        errors.add(:total, :not_divisible) unless (total % by).zero?
        metadata[:rest] = total % by
        total / by
      end

      private

      def check_by
        errors.add(:by, :zero) if by.zero?
      end
    end
  end


  describe "input" do
    it "takes a Hash with string or symbol keys, or keyword arguments" do
      [{ "total" => "4", "by" => "2" }, { total: 4, by: 2 }].each do |raw|
        _(divide.new(raw).total).must_equal 4
        _(divide.call(raw).value).must_equal 2
        _(divide.call!(raw).value).must_equal 2
      end

      _(divide.new(total: 4, by: 2).by).must_equal 2
      _(divide.call(total: 4, by: 2).value).must_equal 2
      _(divide.call!(total: 4, by: 2).value).must_equal 2
    end

    it "ignores unknown keys, and works without any" do
      _(divide.call(total: 4, by: 2, other: 1).ok?).must_equal true
      _(divide.call.errors.attribute_names).must_equal [:total, :by]
    end

    it "key? tells whether the param was sent" do
      action = declare do
        params do
          optional :a, :string, null: true
          optional :b, :string, default: "x"
        end
      end.new(a: nil)

      _([action.key?(:a), action.key?("a"), action.key?(:b)]).must_equal [true, true, false]
      _(action.b).must_equal "x"
    end

    it "to_h has the params sent or with a default, without using the readers" do
      action_class = declare do
        params do
          required :a, :integer
          optional :b, :string, null: true
          optional :c, :string, default: "x"
          optional :d, :string
        end

        def c = "other"
      end

      _(action_class.new("a" => "1", b: nil, other: 1).to_h).must_equal({ a: 1, b: nil, c: "x" })
      _(action_class.new.to_h).must_equal({ c: "x" })
    end
  end


  describe "#valid?" do
    let(:action_class) do
      declare do
        params do
          required :name, :string
          optional :rows, :array do
            required :id, :integer
          end
          validate { errors.add(:base, :from_params) }
        end

        validates :name, presence: true
        validate { errors.add(:rows, :custom) }

        def run
          raise "valid? must not run the action"
        end
      end
    end

    it "gathers the errors of the params and of the action, every time" do
      action = action_class.new(rows: [{ id: "x" }])

      3.times do
        _(action.valid?).must_equal false
        _(action.errors.details).must_equal(
          {
            "rows[0].id": [{ error: :invalid, type: :integer, value: "x" }],
            name: [{ error: :missing }, { error: :blank }],
            base: [{ error: :from_params }],
            rows: [{ error: :custom }],
          }
        )
      end
    end

    it "the errors of the params are the same as those of the schema" do
      action_class = declare do
        params do
          required :missing, :string
          optional :type, :integer
          optional :long, :string, length: { maximum: 1 }, format: { with: /x/, message: "não tem um x" }
          optional :size, :integer, greater_than: 3, if: -> { true }
          optional :tags, :array, of: :string, each: { in: %w[a b] }
          optional :rows, :array do
            optional :id, :integer
            optional :names, :array, of: :string
          end
          validate { errors.add(:base, "um texto", detail: 1) }
        end
      end
      raw = { type: "x", long: "aa", size: 1, tags: ["c", nil], rows: [{ id: "x" }, 1, { names: ["a", 2] }] }
      action = action_class.new(raw)
      expected = action_class.params_schema.parse(raw).errors

      _(action.valid?).must_equal false
      _(action.errors.map { |error| [error.attribute, error.details] })
        .must_equal(expected.map { |error| [error.attribute, error.details] })
      _(action.errors.count).must_equal 11
    end

    it "errors_as_json has the same map as the Result, without running" do
      action = divide.new(total: "x", by: 0)
      _(action.errors_as_json).must_equal({})

      action.valid?
      _(action.errors_as_json).must_equal divide.call(total: "x", by: 0).errors_as_json
      _(action.errors_as_json).must_equal(
        { total: [{ error: :invalid, type: :integer, value: "x" }], by: [{ error: :zero }] }
      )
    end

    it "validate and invalid? do the same" do
      action = action_class.new({})

      _(action.validate).must_equal false
      _(action.errors.count).must_equal 4
      _(action.invalid?).must_equal true
      _(action.errors.count).must_equal 4
    end

    it "failed? considers the errors of the action and the nested ones" do
      action = action_class.new(name: "x", rows: [{}])
      _(action.failed?(:rows)).must_equal false # ainda não validou
      action.valid?

      _([action.failed?(:rows), action.failed?("rows[0]")]).must_equal [true, true]
      _([action.failed?(:name), action.failed?(:row)]).must_equal [false, false]
    end

    it "a rule of the action can use failed?" do
      action = declare do
        params { required :age, :integer }
        validate { errors.add(:base, :skipped) if failed?(:age) }
      end.new(age: "x")

      _(action.valid?).must_equal false
      _(action.errors.details[:base]).must_equal [{ error: :skipped }]
    end

    it "is inherited by a subclass, with the callbacks of Rails" do
      parent = declare do
        include ActiveModel::Validations::Callbacks

        attr_reader :checked

        params { required :a, :string }
        before_validation { @checked = true }
        validates :a, length: { maximum: 1 }
      end
      action = declare(parent).new(a: "xx")

      _(action.valid?).must_equal false
      _(action.errors.details).must_equal({ a: [{ error: :too_long, count: 1 }] })
      _(action.checked).must_equal true
    end
  end


  describe "#read_attribute_for_validation" do
    it "reads public methods, and answers nil for anything else" do
      action = divide.new(total: 4, by: 2)

      _(action.read_attribute_for_validation(:total)).must_equal 4
      _(action.read_attribute_for_validation(:check_by)).must_be_nil
      _(action.read_attribute_for_validation(:"[0].book_id")).must_be_nil
    end

    it "never calls a method of the base class" do
      runs = 0
      action_class = declare do
        def self.name = "RunErrorAction"
        define_method(:run) { runs += 1 }
      end
      action = action_class.new
      %i[run call call! method].each { |name| action.errors.add(name, :invalid) }

      _(action.errors.full_messages.size).must_equal 4
      _(runs).must_equal 0
    end

    it "lets an error path have a message" do
      # XXX: uma classe anônima não tem um nome, que as mensagens do Rails usam
      action_class = declare { def self.name = "PathAction" }
      action = action_class.new
      action.errors.add(:"[0].book_id", :blank)

      _(action.errors.full_messages.size).must_equal 1
    end
  end


  describe "messages" do
    let(:action_class) do
      declare do
        def self.name = "MessagesAction"

        params do
          required :reader, :string
          optional :rows, :array do
            optional :id, :integer
          end
        end

        validate { errors.add(:base, :closed) }
      end
    end

    # XXX: as traduções não são desfeitas: o nome da action só existe neste teste
    before do
      attributes = {
        reader: { missing: "precisa de um nome" },
        rows: { id: { invalid: "não é um número" } },
        base: { closed: "Está fechado" },
      }
      models = { messages_action: { attributes: attributes } }
      I18n.backend.store_translations I18n.locale, activemodel: { errors: { models: models } }
    end

    it "are looked up under the action, for the errors of the params and of its rules" do
      errors = action_class.call(rows: [{ id: "x" }]).errors

      _(errors[:reader]).must_equal ["precisa de um nome"]
      _(errors[:"rows[0].id"]).must_equal ["não é um número"]
      _(errors[:base]).must_equal ["Está fechado"]
    end
  end


  describe "#call" do
    it "returns an ok Result with the value and the metadata" do
      result = divide.call(total: 4, by: 2)

      _(result).must_be_instance_of Actions::Result
      _(result.ok?).must_equal true
      _(result.value).must_equal 2
      _(result.metadata).must_equal({ rest: 0 })
    end

    it "returns an err Result when the validation fails, without calling run" do
      result = divide.call(total: 4, by: 0)

      _(result.err?).must_equal true
      _(result.value).must_be_nil
      _(result.errors.details).must_equal({ by: [{ error: :zero }] })
      _(result.metadata).must_equal({})
    end

    it "returns an err Result, without the value, when run ends with errors" do
      result = divide.call(total: 5, by: 2)

      _(result.err?).must_equal true
      _(result.value).must_be_nil
      _(result.errors.details).must_equal({ total: [{ error: :not_divisible }] })
      _(result.metadata).must_equal({ rest: 1 })
    end

    it "any other exception passes through" do
      action = declare { def run = raise(KeyError, "x") }

      _(-> { action.call }).must_raise KeyError
      _(-> { action.call! }).must_raise KeyError
    end

    it "run must be implemented" do
      _(-> { declare.call }).must_raise NotImplementedError
    end
  end


  describe "#call!" do
    it "returns the Result on success" do
      _(divide.call!(total: 4, by: 2).value).must_equal 2
    end

    it "raises InvalidError when the validation fails, without calling run" do
      error = _(-> { divide.call!(total: 4, by: 0) }).must_raise Actions::InvalidError

      _(error).must_be_kind_of Actions::Error
      _(error.result.errors.details).must_equal({ by: [{ error: :zero }] })
      _(error.result.metadata).must_equal({})
    end

    it "raises RunError when run ends with errors" do
      error = _(-> { divide.call!(total: 5, by: 2) }).must_raise Actions::RunError

      _(error).must_be_kind_of Actions::Error
      _(error.result.value).must_be_nil
      _(error.result.metadata).must_equal({ rest: 1 })
    end

    it "the message has the class, the attributes and the codes, never the values" do
      # XXX: o segundo erro usa um texto como código, o que o Rails aceita
      action = declare do
        def self.name = "SecretAction"
        def self.to_s = name

        params do
          optional :age, :integer
          optional :password, :string, in: ["x"]
        end
        validate { errors.add(:base, "secret is wrong") }
      end
      error = _(-> { action.call!(age: "secret", password: "secret") }).must_raise Actions::InvalidError

      _(error.message).must_equal "SecretAction: age invalid, password inclusion, base (text)"
    end
  end


  describe "an action inside another" do
    def outer(&block)
      declare { define_method(:run, &block) }
    end

    # XXX: o `call` de fora não pode engolir esta exceção: a falha passaria em silêncio
    it "the error of its call! comes out of the outer call and call!" do
      inner = divide

      [[{ total: 1, by: 0 }, Actions::InvalidError], [{ total: 5, by: 2 }, Actions::RunError]].each do |raw, expected|
        action = outer { inner.call!(raw) }

        [:call, :call!].each do |method|
          error = _(-> { action.public_send(method) }).must_raise expected
          _(error.result.errors.attribute_names).must_equal(raw[:by].zero? ? [:by] : [:total])
        end
      end
    end

    it "the errors of its call can be merged, keeping the details" do
      inner = divide
      result = outer { errors.merge! inner.call(total: "x", by: 2).errors }.call

      _(result.errors.details).must_equal({ total: [{ error: :invalid, type: :integer, value: "x" }] })
    end
  end

end
