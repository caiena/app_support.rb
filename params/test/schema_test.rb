# frozen_string_literal: true

require_relative "test_helper"

# Parse de um nível. Declaração, aninhamento e herança estão em test/schema/
describe Params::Schema do

  def declare(&block)
    Class.new(Params::Schema, &block)
  end

  def errors_for(schema, raw)
    schema.parse(raw).errors.details
  end


  describe "input" do
    let(:schema) { declare { optional :a, :integer } }

    it "accepts string and symbol keys, with the same result" do
      _(schema.parse("a" => "1").to_h).must_equal({ a: 1 })
      _(schema.parse(a: "1").to_h).must_equal({ a: 1 })
      _(errors_for(schema, "a" => "x")).must_equal errors_for(schema, a: "x")
      _(schema.parse(ActiveSupport::HashWithIndifferentAccess.new(a: "1")).to_h).must_equal({ a: 1 })
    end

    it "nil counts as an empty Hash" do
      _(schema.parse(nil).to_h).must_equal({})
    end

    it "raises for anything else" do
      [[], "a", 1, Struct.new(:to_unsafe_h).new({ a: 1 })].each do |raw|
        _(-> { schema.parse(raw) }).must_raise ArgumentError
      end
    end

    it "ignores unknown keys" do
      parsed = schema.parse(a: 1, b: 2)

      _(parsed.valid?).must_equal true
      _(parsed.to_h).must_equal({ a: 1 })
    end

    it "never changes the input" do
      nested = declare do
        optional :name, :string, null: true
        optional :ids, :array, of: :integer
        optional :rows, :array do
          optional :id, :integer
        end
      end
      raw = { "name" => "", "ids" => ["1", "x"], "rows" => [{ "id" => "1", "other" => 1 }], "extra" => {} }
      copy = raw.deep_dup

      nested.parse(raw)

      _(raw).must_equal copy
    end

    it "two parses don't share state" do
      schema = declare { optional :ids, :array, of: :integer }

      invalid = schema.parse(ids: ["x"])
      valid = schema.parse(ids: "")
      valid.to_h[:ids] << 1

      _(invalid.valid?).must_equal false
      _(valid.valid?).must_equal true
      _(schema.parse(ids: "").to_h).must_equal({ ids: [] })
    end
  end


  describe "missing, null and empty" do
    let(:schema) do
      declare do
        required :a, :integer
        required :b, :integer, null: true
        optional :c, :integer
        optional :d, :integer, allow_nil: true
      end
    end

    it "a missing key is only an error when required, and is left out of to_h" do
      parsed = schema.parse({})

      _(parsed.errors.details).must_equal({ a: [{ error: :missing }], b: [{ error: :missing }] })
      _(schema.parse(a: 1, b: 2).to_h).must_equal({ a: 1, b: 2 })
    end

    it "null and \"\" are blank for non-nullable params, and null for nullable ones" do
      [nil, ""].each do |empty|
        parsed = schema.parse(a: empty, b: empty, c: empty, d: empty)

        _(parsed.errors.details).must_equal({ a: [{ error: :blank }], c: [{ error: :blank }] })
        _(schema.parse(a: 1, b: empty, d: empty).to_h).must_equal({ a: 1, b: nil, d: nil })
      end
    end

    it "\"\" is an empty collection for non-nullable arrays and hashes, and null for nullable ones" do
      schema = declare do
        optional :list, :array, of: :string
        optional :data, :hash do
          optional :x, :string
        end
        optional :null_list, :array, of: :string, null: true
        optional :null_data, :hash, null: true do
          optional :x, :string
        end
      end

      _(schema.parse(list: "", data: "", null_list: "", null_data: "").to_h)
        .must_equal({ list: [], data: {}, null_list: nil, null_data: nil })
      _(errors_for(schema, list: nil, data: nil)).must_equal({ list: [{ error: :blank }], data: [{ error: :blank }] })
    end
  end


  describe "wrong type" do
    let(:file) { Struct.new(:path).new("/tmp/x") }

    it "is invalid, with the expected type and the value" do
      schema = declare do
        optional :a, :integer
        optional :b, :boolean
        optional :c, :string
        optional :d, :date
      end

      _(errors_for(schema, a: "abc", b: 7, c: false, d: "02/01/2026")).must_equal(
        {
          a: [{ error: :invalid, type: :integer, value: "abc" }],
          b: [{ error: :invalid, type: :boolean, value: 7 }],
          c: [{ error: :invalid, type: :string, value: false }],
          d: [{ error: :invalid, type: :date, value: "02/01/2026" }],
        }
      )
    end

    it "omits the value when it isn't a string, a number or a boolean" do
      schema = declare do
        optional :a, :string
        optional :list, :array, of: :string
        optional :data, :hash do
          optional :x, :string
        end
      end

      [{ "x" => 1 }, [1], file].each do |value|
        _(errors_for(schema, a: value)).must_equal({ a: [{ error: :invalid, type: :string }] })
        _(errors_for(schema, list: [value])).must_equal({ "list[0]": [{ error: :invalid, type: :string }] })
      end

      _(errors_for(schema, list: { "0" => "a" })).must_equal({ list: [{ error: :invalid, type: :array }] })
      _(errors_for(schema, data: ["a"])).must_equal({ data: [{ error: :invalid, type: :hash }] })
    end

    it "type_error: changes the code, for the param and its items" do
      schema = declare do
        optional :a, :integer, type_error: :invalid_type
        optional :list, :array, of: :integer, type_error: :invalid_type
      end

      _(errors_for(schema, a: "x", list: ["y"])).must_equal(
        {
          a: [{ error: :invalid_type, type: :integer, value: "x" }],
          "list[0]": [{ error: :invalid_type, type: :integer, value: "y" }],
        }
      )
      _(errors_for(schema, list: 1)).must_equal({ list: [{ error: :invalid_type, type: :array, value: 1 }] })
    end

    it "a param that failed reads as nil and is still a sent param" do
      parsed = declare { optional :a, :integer }.parse(a: "x")

      _(parsed.a).must_be_nil
      _(parsed.key?(:a)).must_equal true
    end
  end


  describe "conditional required:" do
    it "accepts a lambda, which can read a param declared later" do
      schema = declare do
        param :type, :string, required: -> { file_id.blank? }
        optional :file_id, :integer, null: true
      end

      _(schema.parse(file_id: 1).valid?).must_equal true
      _(errors_for(schema, file_id: nil)).must_equal({ type: [{ error: :missing }] })
      _(errors_for(schema, {})).must_equal({ type: [{ error: :missing }] })
    end

    it "accepts { if:, unless: }" do
      schema = declare do
        param :a, :string, required: { if: -> { key?(:x) }, unless: :skipped? }
        optional :x, :string, null: true
        optional :skip, :boolean

        def skipped? = skip == true
      end

      _(errors_for(schema, x: nil)).must_equal({ a: [{ error: :missing }] })
      _(schema.parse(x: nil, skip: true).valid?).must_equal true
      _(schema.parse({}).valid?).must_equal true
    end

    it "accepts true and false" do
      schema = declare do
        param :a, :string, required: true
        param :b, :string, required: false
      end

      _(errors_for(schema, {})).must_equal({ a: [{ error: :missing }] })
    end

    it "only affects the presence of the key" do
      schema = declare { param :a, :integer, required: -> { false }, greater_than: 0 }

      _(errors_for(schema, a: 0)).must_equal({ a: [{ error: :greater_than, value: 0, count: 0 }] })
    end
  end


  describe "conditions" do
    it "accept a symbol, a lambda with or without argument, or a list" do
      conditions = [
        :ebook?,
        -> { ebook? },
        ->(params) { params.kind == "ebook" },
        [:ebook?, -> { true }],
      ]

      conditions.each do |condition|
        schema = declare do
          optional :kind, :string
          optional :url, :string, presence: true, if: condition
          def ebook? = kind == "ebook"
        end

        _(errors_for(schema, url: " ", kind: "ebook")).must_equal({ url: [{ error: :blank }] })
        _(schema.parse(url: " ", kind: "paper").valid?).must_equal true
      end
    end

    it "every if: must hold, and no unless: can" do
      schema = declare do
        optional :a, :string, presence: { if: [-> { x == 1 }, -> { y == 1 }], unless: [-> { z == 1 }, -> { z == 2 }] }
        %i[x y z].each { |name| optional name, :integer }
      end

      _(schema.parse(a: " ", x: 1, y: 1).valid?).must_equal false
      _(schema.parse(a: " ", x: 1).valid?).must_equal true
      _(schema.parse(a: " ", x: 1, y: 1, z: 2).valid?).must_equal true
    end

    it "if: on a param only conditions its validators, not its type" do
      schema = declare { optional :a, :integer, greater_than: 0, if: -> { false } }

      _(schema.parse(a: 0).valid?).must_equal true
      _(schema.parse(a: "x").valid?).must_equal false
    end

    it "work on class rules and on validate methods" do
      schema = declare do
        optional :kind, :string
        validates :quantity, presence: true, if: -> { kind == "paper" }
        validate :never, if: -> { kind == "other" }
        optional :quantity, :integer, null: true
        def never = errors.add(:kind, :never)
      end

      _(errors_for(schema, kind: "paper")).must_equal({ quantity: [{ error: :blank }] })
      _(errors_for(schema, kind: "other")).must_equal({ kind: [{ error: :never }] })
      _(schema.parse(kind: "ebook").valid?).must_equal true
    end
  end


  describe "param validators" do
    it "run only for params sent, not null and with the right type" do
      schema = declare { optional :a, :integer, null: true, greater_than: 0 }

      _(schema.parse({}).valid?).must_equal true
      _(schema.parse(a: nil).valid?).must_equal true
      _(errors_for(schema, a: "x")).must_equal({ a: [{ error: :invalid, type: :integer, value: "x" }] })
      _(errors_for(schema, a: "0")).must_equal({ a: [{ error: :greater_than, value: 0, count: 0 }] })
    end

    it "null: true with presence: true accepts null, but not blank text" do
      schema = declare { optional :a, :string, null: true, presence: true }

      _(schema.parse(a: nil).to_h).must_equal({ a: nil })
      _(schema.parse(a: "").to_h).must_equal({ a: nil })
      _(errors_for(schema, a: "  ")).must_equal({ a: [{ error: :blank }] })
    end

    it "all validators of one param run, as in Rails" do
      schema = declare { optional :a, :string, length: { minimum: 3 }, format: /\A\d+\z/ }

      _(errors_for(schema, a: "x"))
        .must_equal({ a: [{ error: :too_short, count: 3 }, { error: :invalid, value: "x" }] })
    end

    it "allow_blank: skips blank values" do
      schema = declare { optional :a, :string, format: /\A\d+\z/, allow_blank: true }

      _(schema.parse(a: "  ").valid?).must_equal true
      _(schema.parse(a: "x").valid?).must_equal false
    end

    it "message: doesn't change the code" do
      schema = declare { optional :a, :string, presence: { message: :custom } }

      _(errors_for(schema, a: " ")).must_equal({ a: [{ error: :blank }] })
    end

    it "accepts a custom validator by name" do
      schema = declare do
        optional :url, :string, http_url: true
        optional :other_url, :string
        validates :other_url, http_url: true, allow_nil: true
      end

      _(schema.parse(url: "https://example.test").valid?).must_equal true
      _(schema.parse(url: "ftp://example.test", other_url: "x").errors.attribute_names).must_equal [:url, :other_url]
    end
  end


  describe "class rules" do
    it "run even for params that weren't sent" do
      schema = declare do
        optional :a, :string
        validates :a, presence: true
      end

      _(errors_for(schema, {})).must_equal({ a: [{ error: :blank }] })
    end

    it "skip only the attributes that already failed" do
      schema = declare do
        optional :a, :integer
        optional :b, :integer
        validates :a, :b, presence: true
      end

      _(errors_for(schema, a: "x"))
        .must_equal({ a: [{ error: :invalid, type: :integer, value: "x" }], b: [{ error: :blank }] })
    end

    it "skip an attribute that failed for being missing or by its own validators" do
      schema = declare do
        required :a, :integer
        optional :b, :integer, greater_than: 0
        validates :a, presence: true
        validates :b, numericality: { greater_than: 5 }
      end

      _(errors_for(schema, b: 0))
        .must_equal({ a: [{ error: :missing }], b: [{ error: :greater_than, value: 0, count: 0 }] })
    end

    it "skip a param that failed inside" do
      schema = declare do
        optional :list, :array, of: :integer
        validates :list, length: { maximum: 1 }
      end

      _(schema.parse(list: [1, "x"]).errors.attribute_names).must_equal [:"list[1]"]
      _(schema.parse(list: [1, 2]).errors.attribute_names).must_equal [:list]
    end

    it "accept validates_each and the validates_*_of helpers, one attribute at a time" do
      schema = declare do
        optional :a, :integer
        optional :b, :string
        validates_each(:a, :b) { |params, name, value| params.errors.add(name, :odd_value) if value == "x" }
        validates_length_of :a, :b, minimum: 2, allow_nil: true
      end

      _(schema.parse(a: "x", b: "x").errors.map { |error| [error.attribute, error.type] })
        .must_equal [[:a, :invalid], [:b, :odd_value], [:b, :too_short]]
    end

    # XXX: um validator comum pode comparar vários atributos, então recebe todos de uma vez, como callback
    it "accept a validator that isn't an EachValidator" do
      at_least_one = Class.new(ActiveModel::Validator) do
        def validate(record)
          record.errors.add(:base, :empty) if options[:attributes].all? { |name| record[name].nil? }
        end
      end

      schema = declare do
        optional :a, :string
        optional :b, :string
        validates_with at_least_one, attributes: [:a, :b]
      end

      _(errors_for(schema, {})).must_equal({ base: [{ error: :empty }] })
      _(schema.parse(b: "x").valid?).must_equal true
    end
  end


  describe "validate" do
    it "runs last, with methods and blocks, and can ask what failed" do
      schema = declare do
        optional :from, :date
        optional :to, :date
        validate :check_range
        validate { errors.add(:base, :seen) if failed?(:from) }

        def check_range
          return if failed?(:from) || failed?(:to)

          errors.add(:to, :before_from) if from && to && to < from
        end
      end

      _(errors_for(schema, from: "2026-01-02", to: "2026-01-01")).must_equal({ to: [{ error: :before_from }] })
      _(schema.parse(from: "x", to: "2026-01-01").errors.map(&:type)).must_equal [:invalid, :seen]
      _(schema.parse(from: "2026-01-01", to: "2026-01-02").valid?).must_equal true
    end
  end


  describe "internal:" do
    it "is validated and readable, but isn't in to_h" do
      schema = declare do
        optional :_view, :string, in: %w[public admin], internal: true
        param :id, :integer, required: -> { self[:_view] == "admin" }
      end

      parsed = schema.parse(_view: "public", id: 1)

      _(parsed.to_h).must_equal({ id: 1 })
      _(parsed._view).must_equal "public"
      _(parsed.key?(:_view)).must_equal true
      _(errors_for(schema, _view: "x")).must_equal({ _view: [{ error: :inclusion, value: "x" }] })
      _(errors_for(schema, _view: "admin")).must_equal({ id: [{ error: :missing }] })
    end
  end

end
