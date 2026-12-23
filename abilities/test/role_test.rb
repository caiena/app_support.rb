# frozen_string_literal: true

require_relative "test_helper"

describe Abilities::Role do

  let(:book_class) { Struct.new(:state) }
  let(:loan_class) { Struct.new(:reader) }

  def role(...)
    Abilities::Role.build(...)
  end


  describe ".build" do
    it "returns a role of the class, with the rules of the block" do
      role_class = Class.new(Abilities::Role) do
        def initialize
          super
          can :read, :shelf
        end
      end
      built = role_class.build { can :update, :shelf }

      _(built).must_be_instance_of role_class
      _([built.can?(:read, :shelf), built.can?(:update, :shelf)]).must_equal [true, true]
      _(role_class.new.can?(:update, :shelf)).must_equal false
    end

    it "gives its arguments to the constructor" do
      role_class = Class.new(Abilities::Role) do
        attr_reader :arguments

        def initialize(*args, **options)
          super()
          @arguments = [args, options]
        end
      end

      _(role_class.build(1, name: "Ana") { nil }.arguments).must_equal [[1], { name: "Ana" }]
    end
  end


  describe "rules" do
    it "denies what no rule grants" do
      _(role { nil }.can?(:read, book_class)).must_equal false
      _(role { nil }.cannot?(:read, book_class)).must_equal true
    end

    it "checks the condition only for an instance" do
      books = book_class
      reader = role { can(:show, books) { |book| book.state == "published" } }

      _(reader.can?(:show, books.new("published"))).must_equal true
      _(reader.can?(:show, books.new("draft"))).must_equal false
      _(reader.can?(:show, books)).must_equal true
    end

    it "the last rule that matches wins" do
      _(role { can :read, :all; cannot :read, :shelf }.can?(:read, :shelf)).must_equal false # rubocop:disable Style/Semicolon
      _(role { cannot :read, :shelf; can :read, :all }.can?(:read, :shelf)).must_equal true # rubocop:disable Style/Semicolon
    end
  end


  describe "#audience and #audience?" do
    it "grants the level to every resource, with :all" do
      admin = role { audience :admin, :all }

      _([book_class, book_class.new, :shelf, "shelf", :all].map { |subject| admin.audience?(:admin, subject) })
        .must_equal [true] * 5
    end

    it "grants the level only to the resource" do
      books = book_class
      librarian = role { audience :admin, books }

      _([books, books.new, loan_class, :all].map { |subject| librarian.audience?(:admin, subject) })
        .must_equal [true, true, false, false]
    end

    it "keeps the levels independent" do
      admin = role { audience :admin, :all }

      _([admin.audience?(:public, book_class), admin.audience?(:owner, book_class)]).must_equal [false, false]
    end

    it "isn't an action, and an action isn't an audience" do
      _(role { audience :admin, :all }.can?(:admin, book_class)).must_equal false
      _(role { can :admin, :all }.audience?(:admin, book_class)).must_equal false
    end

    it "is granted by :manage" do
      _(role { can :manage, :all }.audience?(:admin, book_class)).must_equal true
    end
  end


  describe "#revoke_audience" do
    it "takes the level of one resource from a broad grant" do
      loans = loan_class
      editor = role do
        audience :admin, :all
        audience :owner, :all
        revoke_audience :admin, loans
      end

      _([loans, loans.new, book_class, :all].map { |subject| editor.audience?(:admin, subject) })
        .must_equal [false, false, true, true]
      _(editor.audience?(:owner, loans)).must_equal true
    end

    it "has no effect before the grant" do
      loans = loan_class
      editor = role do
        revoke_audience :admin, loans
        audience :admin, :all
      end

      _(editor.audience?(:admin, loans)).must_equal true
    end
  end

end
