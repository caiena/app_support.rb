# frozen_string_literal: true

require_relative "test_helper"

describe Params::Types do

  describe ".fetch" do
    it "returns the default types" do
      {
        string: Params::Types::String,
        integer: Params::Types::Integer,
        decimal: Params::Types::Decimal,
        boolean: Params::Types::Boolean,
        date: Params::Types::Date,
        datetime: Params::Types::DateTime,
      }.each do |name, type_class|
        _(Params::Types.fetch(name)).must_be_instance_of type_class
      end
    end

    it "raises for an unknown name, listing the known ones" do
      error = _(-> { Params::Types.fetch(:text) }).must_raise ArgumentError

      _(error.message).must_match(/unknown type :text/)
      _(error.message).must_match(/:string, :integer, :decimal, :boolean, :date, :datetime/)
    end

    # XXX: são estruturais, e quem os trata é o schema
    it "doesn't know :array and :hash" do
      _(-> { Params::Types.fetch(:array) }).must_raise ArgumentError
      _(-> { Params::Types.fetch(:hash) }).must_raise ArgumentError
    end
  end

  describe ".register" do
    let(:upcase_type) do
      Class.new(Params::Types::Base) do
        def cast(value)
          value.is_a?(String) ? value.upcase : Params::Types::INVALID
        end
      end
    end

    it "adds a type that schemas can use" do
      Params::Types.register(:upcase_for_test, upcase_type.new)

      schema = Class.new(Params::Schema) do
        required :code, :upcase_for_test
        optional :codes, :array, of: :upcase_for_test
      end

      _(schema.parse(code: "ab", codes: ["c"]).to_h).must_equal({ code: "AB", codes: ["C"] })
      _(schema.parse(code: 1).errors.details)
        .must_equal({ code: [{ error: :invalid, type: :upcase_for_test, value: 1 }] })
    end
  end

  describe Params::Types::Base do
    it "requires subclasses to implement #cast" do
      _(-> { Params::Types::Base.new.cast("x") }).must_raise NotImplementedError
    end
  end

end
