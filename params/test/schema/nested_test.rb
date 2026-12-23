# frozen_string_literal: true

require_relative "../test_helper"

# Hashes, arrays de linhas e arrays de escalares
describe Params::Schema do

  def declare(&block)
    Class.new(Params::Schema, &block)
  end

  def errors_for(schema, raw)
    schema.parse(raw).errors.details
  end


  describe ":hash" do
    let(:schema) do
      declare do
        optional :address, :hash, null: true do
          required :city, :string, presence: true
          optional :number, :integer
        end
      end
    end

    it "returns a plain Hash with symbol keys and only the declared params" do
      result = schema.parse("address" => { "city" => "Recife", "number" => "10", "other" => 1 }).to_h

      _(result).must_equal({ address: { city: "Recife", number: 10 } })
      _(result[:address]).must_be_instance_of Hash
    end

    it "imports the errors with the path and the details" do
      _(errors_for(schema, address: { city: " ", number: "x" })).must_equal(
        {
          "address.city": [{ error: :blank }],
          "address.number": [{ error: :invalid, type: :integer, value: "x" }],
        }
      )
      _(errors_for(schema, address: {})).must_equal({ "address.city": [{ error: :missing }] })
      _(errors_for(schema, address: "x")).must_equal({ address: [{ error: :invalid, type: :hash, value: "x" }] })
    end

    it "accepts another schema with schema:" do
      address = declare { required :city, :string }
      schema = declare { required :address, :hash, schema: address }

      _(schema.parse(address: { city: "Recife" }).to_h).must_equal({ address: { city: "Recife" } })
      _(errors_for(schema, address: {})).must_equal({ "address.city": [{ error: :missing }] })
    end

    it "\"\" is still checked against the schema" do
      schema = declare do
        optional :address, :hash do
          required :city, :string
        end
      end

      _(errors_for(schema, address: "")).must_equal({ "address.city": [{ error: :missing }] })
    end

    it "accepts validators on the hash itself, as long as nothing in it failed" do
      schema = declare do
        optional :filter, :hash, presence: true do
          optional :id, :integer
        end
      end

      _(errors_for(schema, filter: {})).must_equal({ filter: [{ error: :blank }] })
      _(schema.parse(filter: { id: "x" }).errors.attribute_names).must_equal [:"filter.id"]
    end
  end


  describe ":array of rows" do
    let(:schema) do
      declare do
        optional :rows, :array, length: { maximum: 3 } do
          optional :id, :integer, null: true, greater_than: 0
          param :name, :string, required: -> { id.blank? }
          validates :name, length: { minimum: 2 }, allow_nil: true
        end
      end
    end

    it "parses each row with its own conditions and rules" do
      _(schema.parse(rows: [{ id: "1" }, { name: "Ana" }]).to_h).must_equal({ rows: [{ id: 1 }, { name: "Ana" }] })
      _(errors_for(schema, rows: [{ id: 0 }, {}, { name: "A" }])).must_equal(
        {
          "rows[0].id": [{ error: :greater_than, value: 0, count: 0 }],
          "rows[1].name": [{ error: :missing }],
          "rows[2].name": [{ error: :too_short, count: 2 }],
        }
      )
    end

    it "a row that isn't a Hash is a type error on its index" do
      _(errors_for(schema, rows: [7, nil, "", [1]])).must_equal(
        {
          "rows[0]": [{ error: :invalid, type: :hash, value: 7 }],
          "rows[1]": [{ error: :invalid, type: :hash }],
          "rows[2]": [{ error: :invalid, type: :hash, value: "" }],
          "rows[3]": [{ error: :invalid, type: :hash }],
        }
      )
    end

    it "accepts validators on the array itself" do
      _(errors_for(schema, rows: Array.new(4) { { id: 1 } })).must_equal({ rows: [{ error: :too_long, count: 3 }] })
    end

    it "accepts another schema with schema:" do
      row = declare { required :id, :integer }
      schema = declare { optional :rows, :array, schema: row }

      _(schema.parse(rows: [{ id: "1" }]).to_h).must_equal({ rows: [{ id: 1 }] })
      _(errors_for(schema, rows: [{ id: 1 }, {}])).must_equal({ "rows[1].id": [{ error: :missing }] })
    end

    # Rails entrega em `_json` o corpo de uma requisição que é um array
    it "parses a top-level _json array" do
      schema = declare do
        required :_json, :array do
          required :code, :string, presence: true
        end
      end

      _(schema.parse("_json" => [{ "code" => "a" }]).to_h).must_equal({ _json: [{ code: "a" }] })
      _(errors_for(schema, "_json" => [{ "code" => "a" }, {}])).must_equal({ "_json[1].code": [{ error: :missing }] })
    end
  end


  describe ":array with of:" do
    it "casts each item" do
      schema = declare { optional :ids, :array, of: :integer }

      _(schema.parse(ids: ["1", 2]).to_h).must_equal({ ids: [1, 2] })
      _(schema.parse(ids: []).to_h).must_equal({ ids: [] })
      _(errors_for(schema, ids: "1")).must_equal({ ids: [{ error: :invalid, type: :array, value: "1" }] })
      _(errors_for(schema, ids: [1, "x", nil, ""])).must_equal(
        {
          "ids[1]": [{ error: :invalid, type: :integer, value: "x" }],
          "ids[2]": [{ error: :blank }],
          "ids[3]": [{ error: :blank }],
        }
      )
    end

    it "presence: applies to the array, for \"\" and []" do
      schema = declare { optional :roles, :array, of: :string, presence: true }

      ["", []].each { |empty| _(errors_for(schema, roles: empty)).must_equal({ roles: [{ error: :blank }] }) }
      _(schema.parse(roles: ["a"]).valid?).must_equal true
    end

    it "each: validates the items" do
      schema = declare { optional :roles, :array, of: :string, each: { presence: true, in: ["a", "b", " "] } }

      _(schema.parse(roles: ["a", "b"]).valid?).must_equal true
      _(errors_for(schema, roles: ["a", " ", "z"])).must_equal(
        { "roles[1]": [{ error: :blank }], "roles[2]": [{ error: :inclusion, value: "z" }] }
      )
    end

    it "each: still validates the good items when others have the wrong type" do
      schema = declare { optional :ids, :array, of: :integer, length: { maximum: 1 }, each: { greater_than: 0 } }

      _(errors_for(schema, ids: ["x", 0, 1, nil])).must_equal(
        {
          "ids[0]": [{ error: :invalid, type: :integer, value: "x" }],
          "ids[3]": [{ error: :blank }],
          "ids[1]": [{ error: :greater_than, value: 0, count: 0 }],
        }
      )
    end

    it "each: runs along with the array's own validators" do
      schema = declare { optional :ids, :array, of: :integer, length: { maximum: 1 }, each: { greater_than: 0 } }

      _(schema.parse(ids: [1, 0]).errors.attribute_names).must_equal [:ids, :"ids[1]"]
    end

    it "each: honors if:, unless: and allow_blank:" do
      schema = declare do
        optional :strict, :boolean
        optional :codes, :array, of: :string, each: { format: /\A\d+\z/, allow_blank: true, if: :strict }
        optional :names, :array, of: :string, each: { length: { minimum: 2 }, unless: -> { strict } }
      end

      _(schema.parse(strict: true, codes: ["1", " ", "x"], names: ["a"]).errors.attribute_names)
        .must_equal [:"codes[2]"]
      _(schema.parse(codes: ["x"], names: ["a"]).errors.attribute_names).must_equal [:"names[0]"]
    end

    it "each: is skipped for null" do
      schema = declare { optional :ids, :array, of: :integer, null: true, each: { greater_than: 0 } }

      _(schema.parse(ids: nil).to_h).must_equal({ ids: nil })
    end

    it "each: accepts a custom validator" do
      schema = declare { optional :urls, :array, of: :string, each: { http_url: true } }

      _(schema.parse(urls: ["https://example.test", "x"]).errors.attribute_names).must_equal [:"urls[1]"]
    end
  end


  it "reports the full path of deep errors" do
    schema = declare do
      optional :groups, :array do
        optional :owner, :hash do
          optional :contacts, :array do
            required :email, :string
            optional :tags, :array, of: :string, each: { in: ["a"] }
          end
        end
      end
    end

    raw = { groups: [{}, { owner: { contacts: [{ email: "x" }, { tags: ["a", "b"] }] } }] }

    _(errors_for(schema, raw)).must_equal(
      {
        "groups[1].owner.contacts[1].email": [{ error: :missing }],
        "groups[1].owner.contacts[1].tags[1]": [{ error: :inclusion, value: "b" }],
      }
    )
    _(schema.parse(raw).failed?(:groups)).must_equal true
    _(schema.parse(raw).failed?("groups[1]")).must_equal true
    _(schema.parse(raw).failed?("groups[0]")).must_equal false
  end

  it "skips internal: params of a nested schema entirely" do
    listing = declare do
      required :_view, :string, in: ["public"], internal: true
      optional :page, :integer
      validates :_view, presence: true
      validate { errors.add(:base, :sent) if key?(:_view) }
    end
    schema = declare do
      required :search, :hash, schema: listing
      optional :searches, :array, schema: listing
    end

    parsed = schema.parse(search: { _view: "x", page: 1 }, searches: [{ page: 2 }])

    _(parsed.errors.details).must_equal({})
    _(parsed.to_h).must_equal({ search: { page: 1 }, searches: [{ page: 2 }] })
    _(errors_for(listing, page: 1)).must_equal({ _view: [{ error: :missing }] })
  end

end
