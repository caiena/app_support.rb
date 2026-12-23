# frozen_string_literal: true

require_relative "../test_helper"

module ObjectTest
  class Author; end

  class Book; end
end

# O tipo `:object`
describe Params::Schema do
  include ActiveSupport::Testing::ConstantStubbing

  def declare(&block)
    Class.new(Params::Schema, &block)
  end

  def errors_for(schema, raw)
    schema.parse(raw).errors.details
  end

  let(:schema) do
    declare do
      optional :author, :object, class_name: "ObjectTest::Author"
      optional :authors, :array, of: :object, class_name: "ObjectTest::Author"
      optional :anything, :object
    end
  end


  it "accepts an instance of class_name:, or of a subclass" do
    author = ObjectTest::Author.new
    parsed = schema.parse(author: author, authors: [author, Class.new(ObjectTest::Author).new])

    _(parsed.valid?).must_equal true
    _(parsed.author).must_be_same_as author
    _(parsed.to_h[:authors].first).must_be_same_as author
  end

  it "anything else is a type error, without the value" do
    _(errors_for(schema, author: ObjectTest::Book.new, authors: [ObjectTest::Author.new, {}])).must_equal(
      { author: [{ error: :invalid, type: :object }], "authors[1]": [{ error: :invalid, type: :object }] }
    )
  end

  it "without class_name:, accepts any object" do
    [false, 0, [], {}, "", Object.new, ObjectTest::Book].each do |value|
      _(schema.parse(anything: value).valid?).must_equal true
      _(schema.parse(anything: value).anything).must_be_same_as value
    end
  end

  it "only nil is empty" do
    _(errors_for(schema, author: nil, authors: [nil], anything: nil)).must_equal(
      { author: [{ error: :blank }], "authors[0]": [{ error: :blank }], anything: [{ error: :blank }] }
    )
    _(errors_for(schema, author: "", authors: [""])).must_equal(
      {
        author: [{ error: :invalid, type: :object, value: "" }],
        "authors[0]": [{ error: :invalid, type: :object, value: "" }],
      }
    )
    _(declare { optional :a, :object, null: true }.parse(a: nil).to_h).must_equal({ a: nil })
  end

  # XXX: em uma associação do ActiveRecord, qualquer um desses métodos faria uma consulta
  it "never compares the value, nor asks whether it's empty" do
    value = Object.new
    %i[== != blank? present? presence empty? any? size to_a each].each do |name|
      value.define_singleton_method(name) { |*| raise "#{name} was called" }
    end
    schema = declare do
      optional :same, :object
      optional :named, :object, class_name: "Object", normalize: ->(object) { object }
      optional :items, :array, of: :object
      optional :other, :object, class_name: "ObjectTest::Book"
      optional :list, :array, of: :string
      optional :text, :string
      optional :fallback, :object, default: -> { same }
    end

    parsed = schema.parse(same: value, named: value, items: [value], other: value, list: value, text: value)

    _(parsed.errors.attribute_names).must_equal [:other, :list, :text]
    _([parsed.same, parsed.named, parsed[:items].first, parsed.fallback].all? { |got| got.equal?(value) })
      .must_equal true
  end

  it "class_name: is only resolved on use" do
    schema = declare { optional :a, :object, class_name: "ObjectTestLate" }
    _(-> { schema.parse(a: 1) }).must_raise NameError

    late = Class.new
    stub_const(Object, :ObjectTestLate, late, exists: false) do
      _(schema.parse(a: late.new).valid?).must_equal true
    end
  end

  it "class_name: raises when the class loads if it isn't a String, or outside :object" do
    [ObjectTest::Author, :author, nil].each do |invalid|
      error = _(-> { declare { optional :a, :object, class_name: invalid } }).must_raise ArgumentError
      _(error.message).must_match(/param :a: class_name: must be a String/)
    end

    [
      proc { optional :a, :string, class_name: "ObjectTest::Book" },
      proc { optional :a, :array, of: :string, class_name: "ObjectTest::Book" },
      proc { optional(:a, :hash, class_name: "ObjectTest::Book") { optional :b, :string } },
    ].each do |declaration|
      error = _(-> { declare(&declaration) }).must_raise ArgumentError
      _(error.message).must_match(/param :a: class_name: is only for :object/)
    end
  end

end
