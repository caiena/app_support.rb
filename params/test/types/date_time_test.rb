# frozen_string_literal: true

require_relative "../test_helper"
require "active_support/time"

describe Params::Types::DateTime do

  let(:type) { Params::Types::DateTime.new }

  it "casts the accepted values" do
    {
      "2026-01-02T10:20:30Z" => DateTime.new(2026, 1, 2, 10, 20, 30),
      "2026-01-02T10:20:30-03:00" => DateTime.new(2026, 1, 2, 10, 20, 30, "-03:00"),
      "2026-01-02T10:20:30-0300" => DateTime.new(2026, 1, 2, 10, 20, 30, "-03:00"),
      "2026-01-02T10:20:30+23:59" => DateTime.new(2026, 1, 2, 10, 20, 30, "+23:59"),
      "2026-01-02T10:20:30.500Z" => DateTime.new(2026, 1, 2, 10, 20, 30.5r),
      DateTime.new(2026, 1, 2) => DateTime.new(2026, 1, 2),
      Time.utc(2026, 1, 2, 10) => DateTime.new(2026, 1, 2, 10),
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
      "2026-01-02T10:20Z",
      "2026-01-02T10:20:30",
      "2026-01-02",
      "2026-01-02 10:20:30Z",
      "2026-01-02T10:20:30+99:99",
      "2026-01-02T10:20:30+24:00",
      "2026-01-02T10:20:30-03:60",
      "2026-01-02T10:20:30-2400",
      "2026-02-31T10:20:30Z",
      "2026-01-02T25:00:00Z",
      "2026-01-02T10:20:30.#{"1" * 200}Z",
      "02/01/2026",
      "jan 3",
      "banana",
      "\xff",
      1_767_348_000,
      1.5,
      Date.new(2026, 1, 2),
      [],
      {},
      Object.new,
    ].each do |value|
      _(type.cast(value)).must_be_same_as Params::Types::INVALID, "expected #{value.inspect} to be invalid"
    end
  end

  it "converts an ActiveSupport::TimeWithZone, keeping the instant and the offset" do
    time = ActiveSupport::TimeZone["America/Sao_Paulo"].local(2026, 1, 2, 10)

    result = type.cast(time)

    _(result).must_be_instance_of DateTime
    _(result).must_equal DateTime.new(2026, 1, 2, 10, 0, 0, "-03:00")
    _(result.offset).must_equal Rational(-3, 24)
  end

end
