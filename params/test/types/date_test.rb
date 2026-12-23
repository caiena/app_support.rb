# frozen_string_literal: true

require_relative "../test_helper"

describe Params::Types::Date do

  let(:type) { Params::Types::Date.new }

  it "casts the accepted values" do
    {
      "2026-02-28" => Date.new(2026, 2, 28),
      "2024-02-29" => Date.new(2024, 2, 29),
      Date.new(2026, 1, 2) => Date.new(2026, 1, 2),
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
      "2026-02-31",
      "2026-13-01",
      "02/01/2026",
      "jan 3",
      "2026-1-2",
      "20260102",
      " 2026-01-02 ",
      "2026-01-02\n",
      "2026-01-02T10:00:00Z",
      "banana",
      "\xff",
      20260102,
      1.5,
      DateTime.new(2026, 1, 2),
      Time.utc(2026, 1, 2),
      [],
      {},
      Object.new,
    ].each do |value|
      _(type.cast(value)).must_be_same_as Params::Types::INVALID, "expected #{value.inspect} to be invalid"
    end
  end

end
