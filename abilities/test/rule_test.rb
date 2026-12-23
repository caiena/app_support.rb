# frozen_string_literal: true

require_relative "test_helper"

# As regras de um papel: que ação, recurso e condição casam
describe Abilities::Rule do

  let(:document) { Struct.new(:state, :pages) }
  let(:book) { Class.new(document) }
  let(:novel) { Class.new(book) }

  def role(&)
    Abilities::Role.build(&)
  end


  describe "actions" do
    it "takes one or a list, as symbols or strings" do
      editor = role { can [:update, "publish"], :book }

      _(%i[update publish destroy].map { |action| editor.can?(action, :book) }).must_equal [true, true, false]
      _(editor.can?("publish", :book)).must_equal true
    end

    it ":read, :create and :update include others, but not the opposite" do
      editor = role { can %i[read create update], :book }
      viewer = role { can :show, :book }

      _(%i[index show new edit destroy].map { |action| editor.can?(action, :book) })
        .must_equal [true, true, true, true, false]
      _([viewer.can?(:read, :book), viewer.can?(:index, :book)]).must_equal [false, false]
    end

    it ":manage is any action" do
      admin = role { can :manage, :book }

      _([admin.can?(:destroy, :book), admin.can?(:anything, :book), admin.can?(:destroy, :loan)])
        .must_equal [true, true, false]
    end
  end


  describe "subjects" do
    it "takes one or a list, and :all is any of them" do
      books = book
      reader = role { can :read, [books, :shelf] }

      _([books, books.new, :shelf, :loan].map { |subject| reader.can?(:read, subject) })
        .must_equal [true, true, true, false]
      _(role { can :read, :all }.can?(:read, :loan)).must_equal true
    end

    it "a class includes its subclasses, but not its parent" do
      books = book
      reader = role { can :read, books }

      _([novel, novel.new, document, document.new].map { |subject| reader.can?(:read, subject) })
        .must_equal [true, true, false, false]
    end

    describe "with single table inheritance" do
      # O que a regra usa de um model do ActiveRecord: `false` em uma subclasse que divide a tabela com a classe pai
      let(:record) { Class.new { def self.descends_from_active_record? = superclass.superclass == Object } }
      let(:media) { Class.new(record) }
      let(:item) { Class.new(media) }
      let(:image) { Class.new(item) }
      let(:folder) { Class.new(media) }

      def answers(role)
        [media, item, image, folder, media.new, item.new, folder.new].map { |subject| role.can?(:show, subject) }
      end

      it "a grant to a subclass also answers for its parent class, but not for the parent's instances" do
        items = item
        expected = [true, true, true, false, false, true, false]

        _(answers(role { can :show, items })).must_equal expected
        _(answers(role { can(:show, items) { true } })).must_equal expected
      end

      it "only the direct parent" do
        images = image

        _(answers(role { can :show, images })).must_equal [false, true, true, false, false, false, false]
      end

      it "a denial does too, unless it has a condition" do
        items = item

        _(answers(role { can :show, :all; cannot :show, items })) # rubocop:disable Style/Semicolon
          .must_equal [false, false, false, true, true, false, true]
        _(answers(role { can :show, :all; cannot(:show, items) { true } })) # rubocop:disable Style/Semicolon
          .must_equal [true, true, true, true, true, false, true]
      end

      it "an audience too" do
        items = item
        reader = role { audience :owner, items }

        _([media, folder].map { |subject| reader.audience?(:owner, subject) }).must_equal [true, false]
      end
    end

    it "a module includes what has it" do
      tagged = Module.new
      page = Class.new { include tagged }
      reader = role { can :read, tagged }

      _([page, page.new, book].map { |subject| reader.can?(:read, subject) }).must_equal [true, true, false]
    end

    it "a text and a class with the same name are different" do
      reader = role { can :read, "String" }

      _([reader.can?(:read, "String"), reader.can?(:read, String)]).must_equal [true, false]
    end
  end


  describe "conditions" do
    def can_with?(values, **conditions)
      books = book
      role { can :read, books, **conditions }.can?(:read, books.new(*values))
    end

    it "a Hash needs every value to match" do
      _(can_with?(["draft", 3], state: "draft", pages: 3)).must_equal true
      _(can_with?(["draft", 4], state: "draft", pages: 3)).must_equal false
    end

    it "a value may be one, an Array, a Range or a symbol" do
      _([can_with?([nil], state: nil), can_with?(["x"], state: nil)]).must_equal [true, false]
      _([can_with?(["b"], state: %w[a b]), can_with?(["c"], state: %w[a b])]).must_equal [true, false]
      _([can_with?(["a", 5], pages: 1..5), can_with?(["a", 6], pages: 1..5)]).must_equal [true, false]
      _([can_with?(["a"], state: :a), can_with?([:a], state: :a), can_with?([:a], state: "a")])
        .must_equal [true, true, false]
    end

    it "a block receives the subject and the other arguments" do
      books = book
      reader = role { can(:read, books) { |item, name| item.state == name } }

      _([reader.can?(:read, books.new("a"), "a"), reader.can?(:read, books.new("a"), "b")]).must_equal [true, false]
      _(reader.authorize!(:read, books.new("a"), "a").state).must_equal "a"
    end

    it "aren't tested with a class: a grant matches, and a denial doesn't" do
      books = book
      limited = role do
        can :read, books
        cannot :read, books, state: "draft"
        cannot(:read, books) { |item| item.pages.zero? }
      end

      _(role { can :read, books, state: "draft" }.can?(:read, books)).must_equal true
      _([books, books.new("open", 1), books.new("draft", 1), books.new("open", 0)].map { |it| limited.can?(:read, it) })
        .must_equal [true, true, false, false]
    end

    it "one that fails leaves the decision to an earlier rule" do
      books = book
      reader = role do
        can :read, books, state: "open"
        can :read, books, state: "draft"
      end

      _(%w[open draft lost].map { |state| reader.can?(:read, books.new(state)) }).must_equal [true, true, false]
    end
  end


  describe "errors when the rule is declared" do
    it "conditions together with a block" do
      error = _(-> { role { can(:read, :book, state: "x") { true } } }).must_raise ArgumentError
      _(error.message).must_match(/either conditions or a block/)
    end

    it "nested conditions" do
      error = _(-> { role { cannot :read, :book, author: { id: 1 } } }).must_raise ArgumentError
      _(error.message).must_match(/nested conditions aren't supported, use a block: \[:author\]/)
    end

    it "an action without a subject, and a rule for an attribute" do
      _(-> { role { can :read } }).must_raise ArgumentError
      _(-> { role { can :update, :book, :title } }).must_raise ArgumentError
    end
  end


  it "a role whose constructor doesn't call super still has rules" do
    role_class = Class.new(Abilities::Role) do
      define_method(:initialize) { can(:read, :book) }
    end

    _([role_class.new.can?(:read, :book), role_class.new.can?(:read, :loan)]).must_equal [true, false]
  end

  it "authorize! returns the subject, or raises with the message" do
    reader = role { can :read, :book }
    error = _(-> { reader.authorize!(:lend, :book, 7, message: "No loans") }).must_raise Abilities::AccessDenied

    _(reader.authorize!(:read, :book)).must_equal :book
    _([error.message, error.action, error.subject, error.conditions]).must_equal ["No loans", :lend, :book, [7]]
  end

end
