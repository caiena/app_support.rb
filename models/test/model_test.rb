# frozen_string_literal: true

require_relative "test_helper"

module ModelTest
  class Book < Models::Model
    attribute :id, :integer
    attribute :title, :string
    attribute :pages, :integer
    attribute :published, :boolean, default: false

    attr_accessor :shelf

    validates :title, presence: true

    def slug
      title&.parameterize
    end
  end

  class Novel < Book; end

  # Sem o atributo `id`
  class Page < Models::Model
    attribute :number, :integer
  end
end

describe Models::Model do

  def declare(&block)
    Class.new(Models::Model, &block)
  end

  describe "attributes" do
    it "casts as Rails does" do
      book = ModelTest::Book.new(id: "1", "title" => 10, pages: "abc", published: "1")

      _(book.attributes).must_equal({ "id" => 1, "title" => "10", "pages" => 0, "published" => true })
    end

    it "is nil, or the default, when it isn't given" do
      expected = { "id" => nil, "title" => nil, "pages" => nil, "published" => false }

      _(ModelTest::Book.new.attributes).must_equal expected
      _(ModelTest::Book.new({}).attributes).must_equal expected
      _(ModelTest::Book.new(nil).attributes).must_equal expected
      _(ModelTest::Book.new(published: nil).published).must_be_nil
    end

    it "new ignores the unknown ones, but accepts any writer" do
      book = ModelTest::Book.new(title: "Iracema", author: "José de Alencar", "slug" => "x", shelf: "A")

      _([book.title, book.shelf, book.slug]).must_equal %w[Iracema A iracema]
      _(book.attributes.keys).must_equal %w[id title pages published]
    end

    it "assign_attributes raises for the unknown ones" do
      error = _ { ModelTest::Book.new.assign_attributes(author: "x") }.must_raise ActiveModel::UnknownAttributeError

      _(error.attribute).must_equal "author"
    end

    it "a subclass has the parent's attributes, and doesn't change them" do
      novel = Class.new(ModelTest::Book) { attribute :genre, :string }

      _(novel.attribute_names).must_equal %w[id title pages published genre]
      _(ModelTest::Book.attribute_names).must_equal %w[id title pages published]
    end

    it "has validations" do
      book = ModelTest::Book.new

      _(book.valid?).must_equal false
      _(book.errors.details).must_equal({ title: [{ error: :blank }] })
    end
  end

  describe "default:" do
    it "each instance has its own copy of an Array or a Hash" do
      model = declare do
        attribute :tags, default: []
        attribute :options, default: { colors: ["red"] }
      end
      first = model.new
      first.tags << "new"
      first.options[:colors] << "blue"
      first.options[:size] = 1

      _([first.tags, first.options]).must_equal [["new"], { colors: %w[red blue], size: 1 }]
      _([model.new.tags, model.new.options]).must_equal [[], { colors: ["red"] }]
    end

    it "the object given to the class isn't changed either, and may be frozen" do
      tags = ["a"].freeze
      model = declare { attribute :tags, default: tags }
      instance = model.new
      instance.tags << "b"

      _(instance.tags).must_equal %w[a b]
      _(tags).must_equal ["a"]
    end

    it "works in a subclass, and with a type" do
      type = Class.new(ActiveModel::Type::Value) { def cast_value(value) = value.map(&:to_s) }.new
      parent = declare { attribute :tags, default: [] }
      child = Class.new(parent) { attribute :codes, type, default: [1] }
      instance = child.new
      instance.tags << "x"
      instance.codes << "2"

      _([instance.tags, instance.codes]).must_equal [["x"], %w[1 2]]
      _([child.new.tags, child.new.codes, parent.new.tags]).must_equal [[], ["1"], []]
    end

    it "a lambda runs for each instance" do
      model = declare { attribute :tags, default: -> { ["a"] } }
      model.new.tags << "b"

      _(model.new.tags).must_equal ["a"]
    end

    it "any other object is used as it is" do
      shelf = Object.new
      model = declare { attribute :shelf, default: shelf }

      _(model.new.shelf).must_be_same_as shelf
    end

    it "is the original value of the attribute" do
      model = declare { attribute :tags, default: [] }
      instance = model.new

      _([instance.changed?, instance.tags_was]).must_equal [false, []]

      instance.tags = ["a"]

      _(instance.changes).must_equal({ "tags" => [[], ["a"]] })
    end
  end

  describe "access by name" do
    let(:book) { ModelTest::Book.new(id: 1, title: "Dom Casmurro", shelf: "A") }

    it "[] calls the method, and is nil for an unknown one" do
      _([book[:title], book["title"]]).must_equal ["Dom Casmurro", "Dom Casmurro"]
      _([book[:slug], book[:shelf]]).must_equal %w[dom-casmurro A]
      _(book[:author]).must_be_nil
    end

    it "key? is only for attributes, even without a value" do
      _([book.key?(:title), book.key?("pages")]).must_equal [true, true]
      _([book.key?(:slug), book.key?(:author)]).must_equal [false, false]
    end

    it "slice and values_at call the methods" do
      _(book.slice(:id, :slug)).must_equal({ "id" => 1, "slug" => "dom-casmurro" })
      _(book.slice([:id])[:id]).must_equal 1
      _(book.values_at(:slug, [:id])).must_equal ["dom-casmurro", 1]
      _ { book.slice(:author) }.must_raise NoMethodError
      _ { book.values_at(:author) }.must_raise NoMethodError
    end

    it "predicates are true when the value is present" do
      _([book.title?, book.pages?, book.published?]).must_equal [true, false, false]
      _(ModelTest::Book.new(title: " ").title?).must_equal false
      _(ModelTest::Book.new(pages: 0).pages?).must_equal true
      _ { book.author? }.must_raise NoMethodError
    end

    it "attribute?, which the predicates use, is private" do
      _(book.respond_to?(:attribute?)).must_equal false
      _ { book.attribute?(:title) }.must_raise NoMethodError
    end
  end

  describe "dirty" do
    it "tracks the changes since new, or since changes_applied" do
      book = ModelTest::Book.new(title: "Senhora")

      _(book.changes).must_equal({ "title" => [nil, "Senhora"] })

      book.changes_applied

      _([book.changed?, book.previous_changes]).must_equal [false, { "title" => [nil, "Senhora"] }]

      book.title = "Iracema"

      _([book.title_changed?, book.title_was, book.pages_changed?]).must_equal [true, "Senhora", false]
    end

    it "a copy is independent" do
      book = ModelTest::Book.new(title: "Senhora")
      copy = book.dup
      copy.title = "Iracema"

      _([book.title, copy.title]).must_equal %w[Senhora Iracema]
    end
  end

  it "is never persisted" do
    book = ModelTest::Book.new(id: 1)

    _([book.persisted?, book.to_param, book.to_key]).must_equal [false, nil, [1]]
  end

  describe "comparison" do
    let(:book) { ModelTest::Book.new(id: 1, title: "a") }

    it "is equal with the same class and id" do
      same = ModelTest::Book.new(id: 1, title: "b")

      _([book == same, book.eql?(same), book === same]).must_equal [true, true, true] # rubocop:disable Style/CaseEquality
      _(book == ModelTest::Book.new(id: 2)).must_equal false
      _(book == ModelTest::Novel.new(id: 1)).must_equal false
      _([book == 1, book == nil]).must_equal [false, false] # rubocop:disable Style/NilComparison
    end

    it "without a value in id, is equal only to itself" do
      blank = ModelTest::Book.new

      _(blank == blank.itself).must_equal true
      _(blank == ModelTest::Book.new).must_equal false
    end

    it "without an id attribute, is equal only to itself" do
      page = ModelTest::Page.new(number: 1)

      _(page == page.itself).must_equal true
      _(page == ModelTest::Page.new(number: 1)).must_equal false
      _(page.eql?(ModelTest::Page.new(number: 1))).must_equal false
      _([page, ModelTest::Page.new(number: 1)].uniq.size).must_equal 2
    end

    it "equal models are one for uniq, for a Hash and for array operations" do
      same = ModelTest::Book.new(id: 1)
      other = ModelTest::Book.new(id: 2)
      novel = ModelTest::Novel.new(id: 1)

      _([book, same, other, novel].uniq.map(&:object_id)).must_equal [book, other, novel].map(&:object_id)
      _({ book => "x" }[same]).must_equal "x"
      _([book, other] - [same]).must_equal [other]
      _([ModelTest::Book.new, ModelTest::Book.new].uniq.size).must_equal 2
    end

    it "works in a case" do
      result = case ModelTest::Book.new(id: 1)
               when ModelTest::Page.new then :page
               when book then :book
               end

      _(result).must_equal :book
      _(book === "x").must_equal false # rubocop:disable Style/CaseEquality
      _(ModelTest::Book === book).must_equal true # rubocop:disable Style/CaseEquality
    end
  end

  describe ".human_enum_name" do
    before do
      I18n.backend.store_translations(
        I18n.locale, { activerecord: { enums: { "model_test/book": { state: { lent: "Emprestado" } } } } }
      )
    end

    it "is the text of the value" do
      _(ModelTest::Book.human_enum_name(:state, :lent)).must_equal "Emprestado"
      _(ModelTest::Book.human_enum_name("state", "lent")).must_equal "Emprestado"
    end

    it "is nil without a value or a text" do
      _(ModelTest::Book.human_enum_name(:state)).must_be_nil
      _(ModelTest::Book.human_enum_name(:state, nil)).must_be_nil
      _(ModelTest::Book.human_enum_name(:state, :other)).must_be_nil
    end
  end

  describe "JSON" do
    let(:book) { ModelTest::Book.new(id: 1, title: "Senhora", shelf: "A") }

    it "has only the attributes" do
      _(book.as_json).must_equal({ "id" => 1, "title" => "Senhora", "pages" => nil, "published" => false })
      _(JSON.parse(book.to_json)).must_equal book.as_json
    end

    it "accepts the options of ActiveModel" do
      _(book.as_json(only: %i[id])).must_equal({ "id" => 1 })
      _(book.as_json(except: %i[pages published], methods: :slug))
        .must_equal({ "id" => 1, "title" => "Senhora", "slug" => "senhora" })
      _(book.as_json(only: %i[id], root: "book")).must_equal({ "book" => { "id" => 1 } })
    end

    it "is read by from_json" do
      _(ModelTest::Book.new.from_json('{"title":"Iracema","pages":"9"}').slice(:title, :pages))
        .must_equal({ "title" => "Iracema", "pages" => 9 })
    end
  end

end
