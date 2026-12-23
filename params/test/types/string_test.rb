# frozen_string_literal: true

require_relative "../test_helper"

describe Params::Types::String do

  let(:type) { Params::Types::String.new }

  it "accepts any string, unchanged" do
    ["texto", "", "  com espaços  ", "12abc", "1.5"].each do |value|
      _(type.cast(value)).must_be_same_as value
    end
  end

  it "rejects everything else" do
    [
      nil,
      1,
      1.5,
      true,
      :symbol,
      Date.new(2026, 1, 2),
      [],
      {},
      Object.new,
    ].each do |value|
      _(type.cast(value)).must_be_same_as Params::Types::INVALID, "expected #{value.inspect} to be invalid"
    end
  end

end
