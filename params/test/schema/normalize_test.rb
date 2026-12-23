# frozen_string_literal: true

require_relative "../test_helper"

# `normalize:`
describe Params::Schema do

  def declare(&block)
    Class.new(Params::Schema, &block)
  end

  it "receives the cast value, before the validations" do
    schema = declare do
      optional :name, :string, normalize: :strip.to_proc, presence: true, length: { maximum: 3 }
      optional :page, :integer, normalize: ->(page) { page.clamp(1, 10) }, greater_than: 0
    end

    _(schema.parse(name: " Ana ", page: "-5").to_h).must_equal({ name: "Ana", page: 1 })
    _(schema.parse(name: "Ana Maria").errors.details).must_equal({ name: [{ error: :too_long, count: 3 }] })
    _(schema.parse(name: "   ").errors.details).must_equal({ name: [{ error: :blank }] })
  end

  it "receives the whole array or hash" do
    schema = declare do
      optional :ids, :array, of: :integer, normalize: :uniq.to_proc, each: { greater_than: 1 }
      optional :rows, :array, normalize: ->(rows) { rows.sort_by { |row| row[:id] } } do
        optional :id, :integer
      end
      optional :address, :hash, normalize: :compact.to_proc do
        optional :city, :string, null: true, normalize: :upcase.to_proc
        optional :street, :string, null: true
      end
    end

    parsed = schema.parse(ids: ["2", 2, "3"], rows: [{ id: 2 }, { id: 1 }], address: { city: "a", street: nil })

    _(parsed.to_h).must_equal({ ids: [2, 3], rows: [{ id: 1 }, { id: 2 }], address: { city: "A" } })
    _(schema.parse(ids: [1, 1]).errors.details).must_equal(
      { "ids[0]": [{ error: :greater_than, value: 1, count: 1 }] }
    )
  end

  it "isn't called for nil, nor when the param has already failed" do
    calls = []
    normalize = ->(value) { calls << value }
    schema = declare do
      optional :a, :string, null: true, normalize: normalize
      optional :b, :integer, normalize: normalize
      optional :c, :array, of: :integer, normalize: normalize
      optional :d, :string, normalize: normalize
    end

    parsed = schema.parse(a: nil, b: "x", c: [1, "x"], d: nil)

    _(calls).must_equal []
    _(parsed.errors.attribute_names).must_equal [:b, :"c[1]", :d]
    _(parsed.to_h).must_equal({ a: nil, b: nil, c: [1, nil], d: nil })
  end

  it "a nil result follows the rule of null:" do
    schema = declare do
      optional :a, :string, null: true, normalize: ->(value) { value.strip.presence }
      optional :b, :string, normalize: ->(value) { value.strip.presence }, length: { minimum: 5 }
    end

    _(schema.parse(a: " ").to_h).must_equal({ a: nil })
    _(schema.parse(a: " ").valid?).must_equal true
    _(schema.parse(b: " ").errors.details).must_equal({ b: [{ error: :blank }] })
  end

  it "accepts any object that responds to call, and raises for the others when the class loads" do
    slugify = Class.new { def self.call(value) = value.parameterize }

    _(declare { optional :a, :string, normalize: slugify }.parse(a: "Ana Maria").a).must_equal "ana-maria"
    _(declare { optional :a, :string, normalize: "x".method(:+) }.parse(a: "y").a).must_equal "xy"

    [:strip, "strip", nil, true].each do |invalid|
      error = _(-> { declare { optional :a, :string, normalize: invalid } }).must_raise ArgumentError
      _(error.message).must_match(/param :a: normalize: must respond to call/)
    end
  end

end
