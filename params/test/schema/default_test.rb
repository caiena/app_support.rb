# frozen_string_literal: true

require_relative "../test_helper"

# `default:`
describe Params::Schema do

  def declare(&block)
    Class.new(Params::Schema, &block)
  end

  it "is used only when the param wasn't sent" do
    schema = declare do
      optional :notify, :boolean, default: true
      optional :draft, :boolean, null: true, default: true
    end

    _(schema.parse({}).to_h).must_equal({ notify: true, draft: true })
    _(schema.parse(notify: false, draft: nil).to_h).must_equal({ notify: false, draft: nil })
    _(schema.parse(notify: nil).errors.details).must_equal({ notify: [{ error: :blank }] })
    _(schema.parse(notify: nil).notify).must_be_nil
    _(schema.parse(notify: "x").to_h).must_equal({ notify: nil, draft: true })
  end

  it "key? is still false" do
    parsed = declare { optional :page, :integer, default: 1 }.parse({})

    _(parsed.key?(:page)).must_equal false
    _([parsed.page, parsed[:page], parsed["page"]]).must_equal [1, 1, 1]
  end

  it "accepts nil and false" do
    schema = declare do
      optional :a, :string, default: nil
      optional :b, :boolean, default: false
    end

    _(schema.parse({}).valid?).must_equal true
    _(schema.parse({}).to_h).must_equal({ a: nil, b: false })
  end

  it "a lambda runs on the instance, in declaration order, after every sent param was read" do
    schema = declare do
      optional :slug, :string, default: -> { name.downcase }
      optional :path, :string, default: ->(params) { "/#{params.slug}/#{page}" }
      optional :late, :string, default: -> { after.inspect }
      optional :after, :string, default: "x"
      optional :name, :string
      optional :page, :integer
    end

    _(schema.parse(name: "ANA", page: "2").to_h)
      .must_equal({ name: "ANA", page: 2, slug: "ana", path: "/ana/2", late: "nil", after: "x" })
  end

  it "two instances never share the value" do
    schema = declare do
      optional :list, :array, of: :string, default: ["a"]
      optional :data, :hash, default: { tags: ["a"] } do
        optional :tags, :array, of: :string
      end
    end

    first = schema.parse({})
    first.list << "b"
    first.data[:tags] << "b"

    _(schema.parse({}).to_h).must_equal({ list: ["a"], data: { tags: ["a"] } })
  end

  it "isn't cast nor normalized, but is validated" do
    schema = declare do
      optional :a, :integer, default: "7", normalize: ->(value) { value + 1 }
      optional :b, :integer, default: 0, greater_than: 0
      optional :c, :array, of: :string, default: ["x"], each: { in: ["y"] }
      validates :a, length: { maximum: 0 }
    end
    parsed = schema.parse({})

    _(parsed.a).must_equal "7"
    _(parsed.errors.details).must_equal(
      {
        b: [{ error: :greater_than, value: 0, count: 0 }],
        "c[0]": [{ error: :inclusion, value: "x" }],
        a: [{ error: :too_long, count: 0 }],
      }
    )
    _(parsed.failed?(:b)).must_equal true
  end

  it "the conditions of required: read the default, but key? tells it wasn't sent" do
    schema = declare do
      optional :kind, :string, default: "link"
      param :url, :string, required: { if: -> { kind == "link" } }
      param :reason, :string, required: { if: -> { key?(:kind) } }
    end

    _(schema.parse({}).errors.details).must_equal({ url: [{ error: :missing }] })
  end

  it "works in rows, in concerns and with internal:" do
    concern = Module.new do
      extend Params::Concern
      optional :per_page, :integer, default: 10
      optional :view, :string, default: "public", internal: true
    end
    schema = Params::Schema.compose(includes: concern) do
      optional :rows, :array do
        optional :position, :integer, default: 0
      end
    end
    parsed = schema.parse(rows: [{}, { position: 2 }])

    _(parsed.to_h).must_equal({ rows: [{ position: 0 }, { position: 2 }], per_page: 10 })
    _(parsed.view).must_equal "public"
  end

  it "raises when the class loads, unless the param is optional" do
    [true, -> { true }, { if: -> { true } }].each do |required|
      error = _(-> { declare { param :a, :string, required: required, default: "x" } }).must_raise ArgumentError
      _(error.message).must_match(/param :a: default: is only for an optional param/)
    end
    _(-> { declare { required :a, :string, default: nil } }).must_raise ArgumentError

    _(declare { param :a, :string, required: false, default: "x" }.parse({}).a).must_equal "x"
  end

end
