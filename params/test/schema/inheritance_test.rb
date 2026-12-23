# frozen_string_literal: true

require_relative "../test_helper"

# Herança e composição
describe Params::Schema do

  def declare(parent = Params::Schema, &block)
    Class.new(parent, &block)
  end

  let(:parent) do
    declare do
      required :id, :integer
      optional :name, :string, presence: true
      validates :id, numericality: { greater_than: 0 }
      validate :check_name

      def check_name
        errors.add(:name, :reserved) if name == "admin"
      end

      def labels = [:parent]
    end
  end


  describe "inheritance" do
    it "a subclass inherits params, rules and validate methods" do
      child = declare(parent) { optional :age, :integer }

      _(child.param_names).must_equal [:id, :name, :age]
      _(child.parse(id: "1", name: "Ana", age: "3").to_h).must_equal({ id: 1, name: "Ana", age: 3 })
      _(child.parse(id: 0, name: "admin").errors.map(&:type)).must_equal [:greater_than, :reserved]
    end

    it "redefining a param replaces it, keeping its position" do
      child = declare(parent) do
        optional :age, :integer
        optional :id, :string, null: true
      end

      _(child.param_names).must_equal [:id, :name, :age]
      _(child.parse(id: nil).errors.map(&:type)).must_equal [:not_a_number] # a regra do pai continua valendo
      _(child.parse(id: "5").to_h).must_equal({ id: "5" })
    end

    it "redefining a param in the same class also drops its previous validators" do
      schema = declare do
        optional :a, :string, in: ["x"]
        optional :b, :string
        optional :a, :string
      end

      _(schema.param_names).must_equal [:a, :b]
      _(schema.parse(a: "z").valid?).must_equal true
    end

    it "never changes the parent class" do
      declare(parent) do
        required :age, :integer
        validates :name, length: { minimum: 10 }
        validate { errors.add(:base, :child) }
      end

      _(parent.param_names).must_equal [:id, :name]
      _(parent.parse(id: 1, name: "Ana").valid?).must_equal true
    end

    it "sees what is declared after the first parse" do
      schema = declare { optional :a, :integer }
      schema.parse(a: 1)

      schema.required :b, :integer
      schema.validates :a, presence: true

      _(schema.parse({}).errors.details).must_equal({ b: [{ error: :missing }], a: [{ error: :blank }] })
    end

    it "a block schema doesn't inherit from the outer schema's parent" do
      child = declare(parent) do
        optional :address, :hash do
          optional :city, :string
        end
      end

      _(child.parse(id: 1, address: {}).to_h).must_equal({ id: 1, address: {} })
    end
  end


  describe ".compose" do
    let(:concern) do
      Module.new do
        extend Params::Concern

        optional :scope, :string
        def labels = super + [:concern]
      end
    end

    it "uses the receiver as the parent" do
      composed = parent.compose { optional :age, :integer }

      _(composed.superclass).must_equal parent
      _(composed.param_names).must_equal [:id, :name, :age]
      _(parent.param_names).must_equal [:id, :name]
    end

    it "extends: replaces the parent" do
      other = declare { optional :other, :string }

      _(parent.compose(extends: other) { optional :age, :integer }.param_names).must_equal [:other, :age]
    end

    it "works without a block, and accepts one concern or a list" do
      _(Params::Schema.compose(extends: parent).param_names).must_equal [:id, :name]
      _(Params::Schema.compose(includes: concern).param_names).must_equal [:scope]
      _(parent.compose(includes: [concern]).param_names).must_equal [:id, :name, :scope]
    end

    it "applies the parent, then the concerns, then the block" do
      composed = parent.compose(includes: [concern]) do
        optional :age, :integer
        def labels = super + [:block]
      end

      _(composed.param_names).must_equal [:id, :name, :scope, :age]
      _(composed.parse({}).labels).must_equal [:parent, :concern, :block]
    end

    it "raises when extends: isn't a schema or includes: isn't a concern" do
      [String, concern, Params::Schema, "PersonParams"].each do |invalid|
        _(-> { Params::Schema.compose(extends: invalid) }).must_raise ArgumentError
      end

      [Module.new, parent, [concern, Comparable]].each do |invalid|
        _(-> { Params::Schema.compose(includes: invalid) }).must_raise ArgumentError
      end
    end
  end

end
