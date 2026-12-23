# frozen_string_literal: true

require_relative "../test_helper"

describe Params::Types::Boolean do

  let(:type) { Params::Types::Boolean.new }

  it "casts the accepted values to true" do
    [true, 1, "1", "on", "On", "ON", "t", "true", "True", "TRUE", "T", "y", "yes", "Yes", "YES", "Y"].each do |value|
      _(type.cast(value)).must_be_same_as true, "casting #{value.inspect}"
    end
  end

  it "casts the accepted values to false" do
    [
      false, 0, "0", "off", "Off", "OFF", "f", "false", "False", "FALSE", "F", "n", "no", "No", "NO", "N",
    ].each do |value|
      _(type.cast(value)).must_be_same_as false, "casting #{value.inspect}"
    end
  end

  it "rejects everything else" do
    [
      "",
      nil,
      "banana",
      " true ",
      "tRuE",
      2,
      -1,
      1.0,
      0.0,
      "1.0",
      :symbol,
      [],
      {},
      Object.new,
    ].each do |value|
      _(type.cast(value)).must_be_same_as Params::Types::INVALID, "expected #{value.inspect} to be invalid"
    end
  end

end
