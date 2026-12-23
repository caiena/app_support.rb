# frozen_string_literal: true

require_relative "test_helper"

describe Actions::Result do

  let(:errors) { ActiveModel::Errors.new(Object.new) }

  def result(value: 1)
    Actions::Result.new(value: value, errors: errors, metadata: { total: 3 })
  end

  it "without errors, is ok and has the value" do
    _([result.ok?, result.err?]).must_equal [true, false]
    _(result.value).must_equal 1
    _(result.errors_as_json).must_equal({})
    _(result.metadata).must_equal({ total: 3 })
  end

  it "with errors, is err and never has the value" do
    errors.add(:name, :blank)

    _([result.ok?, result.err?]).must_equal [false, true]
    _(result.value).must_be_nil
    _(result.metadata).must_equal({ total: 3 })
  end

  it "errors_as_json maps each attribute to its codes and details" do
    errors.add(:name, :blank)
    errors.add(:name, :too_long, count: 3)
    errors.add(:"[0].book_id", :invalid, type: :integer, value: "x")

    _(result.errors_as_json).must_equal(
      {
        name: [{ error: :blank }, { error: :too_long, count: 3 }],
        "[0].book_id": [{ error: :invalid, type: :integer, value: "x" }],
      }
    )
  end

  it "has only the documented methods" do
    _(Actions::Result.public_instance_methods(false).sort)
      .must_equal %i[err? errors errors_as_json metadata ok? value]
  end

end
