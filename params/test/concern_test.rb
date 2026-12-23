# frozen_string_literal: true

require_relative "test_helper"

# XXX: módulos nomeados, e não `Module.new`, para cobrir constantes e `include` em uma classe nomeada
module ParamsConcernTest
  module Audience
    extend Params::Concern

    AUDIENCES = %w[public admin].freeze

    optional :audience, :string, in: AUDIENCES

    class_methods do
      def audience_param = :audience
    end

    def labels = super + [:audience]
  end

  module Owner
    extend Params::Concern

    param :owner_id, :integer, required: { if: -> { key?(:owner_type) } }
    optional :owner_type, :string
    validates :owner_type, presence: true, if: -> { key?(:owner_id) }
    validate :check_owner

    def labels = super + [:owner]

    private

    def check_owner
      errors.add(:owner_id, :reserved) if owner_id == 99
    end
  end

  # concern que depende de outro
  module Listing
    extend Params::Concern
    include Audience

    optional :page, :integer
  end

  class Base < Params::Schema
    required :id, :integer

    def labels = [:base]
  end

  class WithDefaultPage < Params::Schema
    include Listing

    def page = super || 1
  end

  class Named < Base
    include Owner

    optional :name, :string
  end
end


describe Params::Concern do

  let(:base) { ParamsConcernTest::Base }
  let(:audience) { ParamsConcernTest::Audience }
  let(:owner) { ParamsConcernTest::Owner }
  let(:listing) { ParamsConcernTest::Listing }


  it "gives the schema its params, rules, methods, constants and class methods" do
    schema = base.compose(includes: [audience, owner])

    _(schema.param_names).must_equal [:id, :audience, :owner_id, :owner_type]
    _(schema::AUDIENCES).must_equal %w[public admin]
    _(schema.audience_param).must_equal :audience
    _(schema.parse(id: 1, audience: "x").errors.details).must_equal({ audience: [{ error: :inclusion, value: "x" }] })
    _(schema.parse(id: 1, owner_type: "Person").errors.details).must_equal({ owner_id: [{ error: :missing }] })
    _(schema.parse(id: 1, owner_id: 1).errors.details).must_equal({ owner_type: [{ error: :blank }] })
    _(schema.parse(id: 1, owner_id: 99, owner_type: "x").errors.details)
      .must_equal({ owner_id: [{ error: :reserved }] })
  end

  it "super runs through the parent, each concern in order and the block" do
    schema = base.compose(includes: [audience, owner]) { def labels = super + [:block] }

    _(schema.parse(id: 1).labels).must_equal [:base, :audience, :owner, :block]
  end

  it "the last definition of a param wins" do
    other = Module.new do
      extend Params::Concern
      optional :audience, :integer
      optional :id, :string
    end

    _(base.compose(includes: [audience, other]).parse(id: "a", audience: 1).to_h).must_equal({ id: "a", audience: 1 })
    _(base.compose(includes: [other, audience]).parse(id: "a", audience: "admin").valid?).must_equal true
    _(base.compose(includes: [other]) { optional :audience, :boolean }.parse(audience: true).to_h)
      .must_equal({ audience: true })
  end

  it "doesn't change the parent class" do
    base.compose(includes: [audience, owner])

    _(base.param_names).must_equal [:id]
    _(base.respond_to?(:audience_param)).must_equal false
  end

  it "works with a plain include in a named class" do
    _(ParamsConcernTest::Named.param_names).must_equal [:id, :owner_id, :owner_type, :name]
    _(ParamsConcernTest::Named.parse(id: 1, owner_id: 99, owner_type: "x").valid?).must_equal false
  end

  it "one concern used by two schemas doesn't mix them" do
    rows = Module.new do
      extend Params::Concern
      optional :rows, :array do
        required :id, :integer
      end
    end

    first = Params::Schema.compose(includes: rows) { optional :a, :string }
    second = Params::Schema.compose(includes: rows) { optional :b, :string }
    first.validates :a, presence: true

    _(first.param_names).must_equal [:rows, :a]
    _(second.param_names).must_equal [:rows, :b]
    _(second.parse(rows: [{}]).errors.details).must_equal({ "rows[0].id": [{ error: :missing }] })
    _(first.parse({}).valid?).must_equal false
    _(second.parse({}).valid?).must_equal true
  end

  it "a concern that includes another gets the other's params first" do
    schema = base.compose(includes: listing)

    _(schema.param_names).must_equal [:id, :audience, :page]
    _(schema.audience_param).must_equal :audience
    _(base.compose(includes: [audience, listing]).param_names).must_equal [:id, :audience, :page]
  end

  it "including again what the parent already has changes nothing" do
    parent = base.compose(includes: audience) { optional :audience, :integer }

    _(parent.compose(includes: audience).parse(id: 1, audience: 5).valid?).must_equal true
  end

  # XXX: o bloco do `included` retornar false já fez a inclusão parecer que não tinha acontecido
  it "accepts other macros in an included block, whatever it returns" do
    at_least_one = Class.new(ActiveModel::Validator) do
      def validate(record)
        record.errors.add(:base, :empty) if record.to_h.empty?
      end
    end
    concern = Module.new do
      extend Params::Concern

      optional :a, :string

      included do
        validates_with at_least_one
        false
      end
    end

    schema = Params::Schema.compose(includes: concern)

    _(schema.param_names).must_equal [:a]
    _(schema.parse({}).errors.details).must_equal({ base: [{ error: :empty }] })
  end

  describe "readers" do
    def concern(&block)
      Module.new do
        extend Params::Concern
        module_eval(&block)
      end
    end

    let(:page) { concern { optional :page, :integer } }

    it "a concern can override the reader of its own param" do
      own = concern do
        optional :page, :integer
        def page = self[:page] || 1
      end
      schema = Params::Schema.compose(includes: own)

      _(schema.parse({}).page).must_equal 1
      _(schema.parse(page: 2).page).must_equal 2
    end

    it "a later concern can override it, with or without super" do
      fixed = concern { def page = 42 }
      doubled = concern { def page = super * 2 }

      _(Params::Schema.compose(includes: [page, fixed]).parse(page: 3).page).must_equal 42
      _(Params::Schema.compose(includes: [page, doubled]).parse(page: 3).page).must_equal 6
      _(Params::Schema.compose(includes: [fixed, page]).parse(page: 3).page).must_equal 3
    end

    it "the block can override it with super" do
      schema = Params::Schema.compose(includes: page) { def page = super || 1 }

      _(schema.parse({}).page).must_equal 1
      _(schema.parse(page: 2).page).must_equal 2
    end

    it "a named class that includes the concern can override it with super" do
      _(ParamsConcernTest::WithDefaultPage.parse({}).page).must_equal 1
      _(ParamsConcernTest::WithDefaultPage.parse(page: 2).page).must_equal 2
    end

    it "a concern that includes another can override its reader with super" do
      included = page
      outer = concern do
        include included
        def page = super || 1
      end

      _(Params::Schema.compose(includes: outer).parse({}).page).must_equal 1
      _(Params::Schema.compose(includes: [page, outer]).parse(page: 2).page).must_equal 2
    end

    it "conditions read the overridden value" do
      schema = Params::Schema.compose(
        includes: concern do
          optional :kind, :string
          param :url, :string, required: { if: -> { kind == "link" } }
          def kind = self[:kind]&.downcase
        end
      )

      _(schema.parse(kind: "LINK").errors.details).must_equal({ url: [{ error: :missing }] })
    end

    it "a param redeclared later is read with its new value" do
      own = concern do
        optional :page, :integer
        def page = self[:page] || 1
      end
      by_block = Params::Schema.compose(includes: own) { optional :page, :string }
      by_concern = Params::Schema.compose(includes: [own, concern { optional :page, :string }])

      [by_block, by_concern].each do |schema|
        _(schema.parse(page: "x").page).must_equal "x"
        _(schema.parse({}).page).must_be_nil
      end
    end

    it "a param named like an existing method gets none" do
      schema = Params::Schema.compose(
        includes: concern do
          optional :format, :string
          optional :errors, :string
        end
      )
      parsed = schema.parse(format: "pdf", errors: "x")

      _(parsed[:format]).must_equal "pdf"
      _(parsed.errors).must_be_instance_of ActiveModel::Errors
      _(parsed.valid?).must_equal true
    end
  end


  it "raises when prepended" do
    _(-> { Class.new(Params::Schema).prepend(audience) }).must_raise ArgumentError
    _(-> { Module.new { extend Params::Concern }.prepend(audience) }).must_raise ArgumentError
  end

  it "raises when included in a class that isn't a schema" do
    _(-> { Class.new.include(audience) }).must_raise ArgumentError
    _(-> { Class.new.include(listing) }).must_raise ArgumentError
  end

  it "raises when included in a module that isn't a concern" do
    _(-> { Module.new.include(audience) }).must_raise ArgumentError
  end

end
