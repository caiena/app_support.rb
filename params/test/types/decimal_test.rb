# frozen_string_literal: true

require_relative "../test_helper"

describe Params::Types::Decimal do

  let(:type) { Params::Types::Decimal.new }

  it "casts the accepted values" do
    {
      1 => BigDecimal("1"),
      1.0 => BigDecimal("1"),
      1.5 => BigDecimal("1.5"),
      0.1 => BigDecimal("0.1"),
      1e-7 => BigDecimal("0.0000001"),
      BigDecimal("2.50") => BigDecimal("2.5"),
      "1.0" => BigDecimal("1"),
      " 5 " => BigDecimal("5"),
      "-10.25" => BigDecimal("-10.25"),
      "+3" => BigDecimal("3"),
    }.each do |value, expected|
      result = type.cast(value)

      _(result).must_equal expected, "casting #{value.inspect}"
      _(result).must_be_kind_of expected.class
    end
  end

  it "rejects everything else" do
    [
      "",
      nil,
      "12abc",
      "1_000",
      "1__0",
      "10,5",
      "1.",
      ".5",
      "1e3",
      "NaN",
      "Infinity",
      Float::INFINITY,
      Float::NAN,
      BigDecimal("NaN"),
      "banana",
      "1\n2",
      "\xff",
      true,
      [],
      {},
      Object.new,
    ].each do |value|
      _(type.cast(value)).must_be_same_as Params::Types::INVALID, "expected #{value.inspect} to be invalid"
    end
  end

end
