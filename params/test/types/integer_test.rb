# frozen_string_literal: true

require_relative "../test_helper"

describe Params::Types::Integer do

  let(:type) { Params::Types::Integer.new }

  it "casts the accepted values" do
    {
      0 => 0,
      -3 => -3,
      "5" => 5,
      " 5 " => 5,
      "+5" => 5,
      "-5" => -5,
      "012" => 12,
      "1_000" => 1_000,
      "99999999999999999999" => 99_999_999_999_999_999_999,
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
      " ",
      "12abc",
      "1__0",
      "0x1f",
      "0b1",
      1.0,
      "1.0",
      1.5,
      "1.5",
      "10,5",
      "NaN",
      Float::INFINITY,
      "banana",
      "\xff",
      BigDecimal("1"),
      true,
      [],
      {},
      Object.new,
    ].each do |value|
      _(type.cast(value)).must_be_same_as Params::Types::INVALID, "expected #{value.inspect} to be invalid"
    end
  end

end
