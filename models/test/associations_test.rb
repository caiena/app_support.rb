# frozen_string_literal: true

require_relative "test_helper"

module AssociationsTest
  class Author < Models::Model
    attribute :id, :integer
    attribute :name, :string
  end

  class Poet < Author; end

  # Com `build`, como os models que escolhem a subclasse pelo tipo
  class Attachment < Models::Model
    attribute :name, :string

    def self.build(attrs = {})
      (attrs[:type] == "image" ? Image : self).new(attrs)
    end
  end

  class Image < Attachment; end

  # Não são models. `build` só é usado em um Models::Model.
  Review = Struct.new(:text) do
    def self.build(*) = raise("not used")
  end

  class Cover
    attr_reader :color

    def initialize(color)
      @color = color
    end
  end

  class Book < Models::Model
    attribute :id, :integer
    attribute :author_id, :integer
    attribute :title, :string

    belongs_to :author, class_name: "AssociationsTest::Author"
    belongs_to :editor, class_name: "AssociationsTest::Author", foreign_key: :author_id
    belongs_to :unknown

    has_one :cover, class_name: "AssociationsTest::Cover"
    has_one :attachment, class_name: "AssociationsTest::Attachment"
    has_one :sequel, class_name: "AssociationsTest::Book"

    has_many :authors, class_name: "AssociationsTest::Author", foreign_key: "book_id"
    has_many :attachments, class_name: "AssociationsTest::Attachment"
    has_many :reviews, class_name: "AssociationsTest::Review"
    has_many :covers, class_name: "AssociationsTest::Cover"

    alias_association :writer, :author
    alias_association :writers, :authors
  end
end

# Sem `class_name:`, a classe vem do nome da associação
class AssociationsTestSource < Models::Model
  attribute :name, :string
end

describe Models::Associations do

  let(:model) { AssociationsTest::Book }
  let(:ana) { AssociationsTest::Author.new(name: "Ana") }
  let(:bia) { AssociationsTest::Author.new(name: "Bia") }

  describe "belongs_to and has_one" do
    it "converts a Hash" do
      _(model.new(author: { "name" => "Ana", "other" => 1 }).author).must_be_instance_of AssociationsTest::Author
      _(model.new(author: { name: "Ana" }).author.name).must_equal "Ana"
      _(model.new(sequel: { sequel: { title: "3" } }).sequel.sequel.title).must_equal "3"
    end

    it "keeps an instance, also of a subclass" do
      poet = AssociationsTest::Poet.new

      _(model.new(author: ana).author).must_be_same_as ana
      _(model.new(author: poet).author).must_be_same_as poet
    end

    it "is nil without a value" do
      book = model.new(author: { name: "Ana" })
      book.author = nil

      _([book.author, model.new.author, model.new.cover]).must_equal [nil, nil, nil]
    end

    it "gives any other value to new, which may be of any class" do
      _(model.new(cover: "red").cover.color).must_equal "red"
      _(model.new(author: {}).author.attributes).must_equal({ "id" => nil, "name" => nil })
      _ { model.new(author: "Ana") }.must_raise NoMethodError
    end

    it "doesn't use build" do
      _(model.new(attachment: { type: "image" }).attachment).must_be_instance_of AssociationsTest::Attachment
    end

    it "doesn't write the foreign key" do
      book = model.new(author: { id: 1 }, editor: { id: 2 }, author_id: 3)

      _([book.author_id, book.author.id, book.editor.id]).must_equal [3, 1, 2]
      _(model.new(author_id: 3).author).must_be_nil
    end
  end

  describe "has_many" do
    it "converts an Array of Hashes" do
      authors = model.new(authors: [{ name: "Ana" }, { "name" => "Bia" }]).authors

      _(authors.map(&:class).uniq).must_equal [AssociationsTest::Author]
      _(authors.map(&:name)).must_equal %w[Ana Bia]
    end

    it "keeps the same Array when all are instances" do
      authors = [ana, AssociationsTest::Poet.new]

      _(model.new(authors: authors).authors).must_be_same_as authors
    end

    it "converts only what isn't an instance yet" do
      from_instance = model.new(authors: [ana, { name: "Bia" }]).authors
      from_hash = model.new(authors: [{ name: "Ana" }, bia]).authors

      _(from_instance.map(&:name)).must_equal %w[Ana Bia]
      _(from_instance.first).must_be_same_as ana
      _(from_hash.map(&:name)).must_equal %w[Ana Bia]
      _(from_hash.last).must_be_same_as bia
    end

    it "converting doesn't change the given Array" do
      authors = [ana, { name: "Bia" }].freeze
      model.new(authors: authors)

      _(authors).must_equal [ana, { name: "Bia" }]
    end

    it "is an empty Array without a value, always the same one" do
      book = model.new

      _([book.authors, model.new(authors: nil).authors, model.new(authors: []).authors]).must_equal [[], [], []]

      book.authors << ana

      _(book.authors).must_equal [ana]
      _(model.new.authors).must_equal []
    end

    it "an empty Array is copied" do
      authors = [].freeze
      book = model.new(authors: authors)
      book.authors << ana

      _([book.authors, authors]).must_equal [[ana], []]
    end

    it "a nil item is a model without values" do
      _(model.new(authors: [nil]).authors.map(&:attributes)).must_equal [{ "id" => nil, "name" => nil }]
      _(model.new(authors: [ana, nil]).authors.map(&:name)).must_equal ["Ana", nil]
    end

    it "raises for anything else" do
      error = _ { model.new(authors: { name: "Ana" }) }.must_raise ArgumentError

      _(error.message)
        .must_equal 'has_many association "authors" cannot be set with type Hash - only nil and Array allowed'
      _ { model.new(authors: "Ana") }.must_raise ArgumentError
    end

    it "uses build, when the model has it" do
      image = AssociationsTest::Image.new
      attachments = model.new(attachments: [{ type: "image" }, { type: "other" }, image]).attachments

      _(attachments.map(&:class)).must_equal [AssociationsTest::Image, AssociationsTest::Attachment, AssociationsTest::Image]
      _(attachments.last).must_be_same_as image
    end

    it "accepts classes that aren't models, without build" do
      _(model.new(reviews: ["good"]).reviews).must_equal [AssociationsTest::Review.new("good")]
    end

    it "accepts a class that needs arguments in new" do
      _(model.new(covers: ["red"]).covers.map(&:color)).must_equal ["red"]
      _(model.new(covers: nil).covers).must_equal []
    end
  end

  describe "the class of the association" do
    let(:sourced) do
      Class.new(Models::Model) do
        belongs_to :associations_test_source
        has_many :associations_test_sources
      end
    end

    it "comes from the name, in the singular" do
      instance = sourced.new(associations_test_source: { name: "a" }, associations_test_sources: [{ name: "b" }])

      _(instance.associations_test_source).must_be_instance_of AssociationsTestSource
      _(instance.associations_test_sources.first).must_be_instance_of AssociationsTestSource
    end

    it "is only found when a value is set" do
      _(model.new.unknown).must_be_nil
      _ { model.new(unknown: {}) }.must_raise NameError
    end
  end

  it "alias_association has another name for the same value" do
    book = model.new(writer: { name: "Ana" }, writers: [{ name: "Bia" }])

    _([book.author.name, book.authors.first.name]).must_equal %w[Ana Bia]

    book.author = bia

    _(book.writer).must_be_same_as bia
  end

  it "aren't attributes" do
    book = model.new(author: { name: "Ana" }, authors: [{ name: "Bia" }])

    _(book.key?(:author)).must_equal false
    _(book.changed?).must_equal false
    _(book[:author].name).must_equal "Ana"
    _(book.as_json).must_equal({ "id" => nil, "author_id" => nil, "title" => nil })
  end

  it "are in the JSON with include:" do
    book = model.new(author: { name: "Ana" }, authors: [{ name: "Bia" }])

    _(book.as_json(only: :id, include: [:author, :editor, { authors: { only: :name } }]))
      .must_equal({ "id" => nil, "author" => { "id" => nil, "name" => "Ana" }, "authors" => [{ "name" => "Bia" }] })
  end

  it "are inherited, and can be redefined with super" do
    child = Class.new(model) do
      def author
        super || AssociationsTest::Author.new(name: "?")
      end
    end

    _([child.new.author.name, child.new(author: ana).author.name]).must_equal ["?", "Ana"]
  end

end
