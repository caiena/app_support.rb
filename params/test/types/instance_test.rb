# frozen_string_literal: true

require_relative "../test_helper"

describe Params::Types::Instance do

  it "without a class name, accepts anything" do
    [1, "x", false, Object].each { |value| _(Params::Types::Instance.new.cast(value)).must_be_same_as value }
  end

  it "with a class name, accepts what is_a? accepts" do
    type = Params::Types::Instance.new("Numeric")

    _(type.cast(1)).must_equal 1
    _(type.cast(1.5)).must_equal 1.5
    _(type.cast("1")).must_be_same_as Params::Types::INVALID
    _(type.cast(Integer)).must_be_same_as Params::Types::INVALID
  end

end
