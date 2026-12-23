# frozen_string_literal: true

require_relative "test_helper"

describe Params::InvalidError do

  def error_for(raw, &block)
    Params::InvalidError.new(Class.new(Params::Schema, &block).parse(raw).errors)
  end

  it "carries the errors, with a fixed message" do
    error = error_for({}) { required :id, :integer }

    _(error).must_be_kind_of StandardError
    _(error.message).must_equal "invalid params"
    _(error.errors).must_be_instance_of ActiveModel::Errors
  end

  it "groups the details by path, with string keys" do
    error = error_for({ rows: [{ id: 0 }], name: "x" }) do
      optional :name, :string, length: { minimum: 3 }, format: /\A\d+\z/
      optional :rows, :array do
        optional :id, :integer, greater_than: 0
      end
    end

    _(error.errors_as_json).must_equal(
      {
        "rows[0].id" => [{ error: :greater_than, value: 0, count: 0 }],
        "name" => [{ error: :too_short, count: 3 }, { error: :invalid, value: "x" }],
      }
    )
  end

  it "removes the _json prefix of array bodies" do
    schema = proc do
      required :_json, :array do
        required :code, :string
        optional :_json, :string
      end
    end

    _(error_for({ _json: [{}, 1] }, &schema).errors_as_json).must_equal(
      { "[0].code" => [{ error: :missing }], "[1]" => [{ error: :invalid, type: :hash, value: 1 }] }
    )
    _(error_for({}, &schema).errors_as_json).must_equal({ "" => [{ error: :missing }] })
    _(error_for({ _json: [{ code: "a", _json: 1 }] }, &schema).errors_as_json.keys).must_equal ["[0]._json"]
  end

  it "keeps names that only start with _json" do
    error = error_for({ _json_ids: ["x"] }) do
      required :_jsonp, :string
      optional :_json_ids, :array, of: :integer
    end

    _(error.errors_as_json.keys).must_equal ["_json_ids[0]", "_jsonp"]
  end

end
