# frozen_string_literal: true

require_relative "../test_helper"

# Declaração dos parâmetros e leitores
describe Actions::Action do

  def declare(parent = Actions::Action, &block)
    Class.new(parent, &block)
  end

  def concern(&block)
    Module.new do
      extend Params::Concern
      module_eval(&block)
    end
  end


  describe ".params" do
    it "accepts a block, extends: and includes:, together or alone" do
      base = Class.new(Params::Schema) { optional :a, :string }
      paginated = concern { optional :b, :string }

      together = declare { params(extends: base, includes: paginated) { optional :c, :string } }

      _(together.params_schema.param_names).must_equal [:a, :b, :c]
      _(together.new(a: "1", b: "2", c: "3").then { |action| [action.a, action.b, action.c] }).must_equal %w[1 2 3]
      _(declare { params extends: base }.new(a: "1").a).must_equal "1"
      _(declare { params includes: [paginated] }.new(b: "2").b).must_equal "2"
    end

    it "calling it again adds to the schema" do
      action = declare do
        params { optional :a, :string }
        params { optional :b, :string }
      end

      _(action.params_schema.param_names).must_equal [:a, :b]
      _(action.new(a: "1", b: "2").a).must_equal "1"
    end

    it "a subclass adds to its parent's params, never changing them" do
      parent = declare { params { optional :a, :string } }
      child = declare(parent) do
        params do
          required :a, :integer
          optional :b, :string
        end
      end

      _(child.params_schema.param_names).must_equal [:a, :b]
      _(child.new(a: "1").a).must_equal 1
      _(parent.params_schema.param_names).must_equal [:a]
      _(parent.new(a: "1").a).must_equal "1"
      _(parent.new.respond_to?(:b)).must_equal false
      _(declare(parent).params_schema).must_be_same_as parent.params_schema
    end

    it "raises when called with nothing" do
      [-> { declare { params } }, -> { declare { params includes: [] } }].each do |declaration|
        error = _(declaration).must_raise ArgumentError
        _(error.message).must_match(/params needs a block, extends: or includes:/)
      end
    end

    it "extends: raises when it would drop params, own or inherited" do
      base = Class.new(Params::Schema) { optional :b, :string }
      parent = declare { params { optional :a, :string } }

      [-> { parent.params extends: base }, -> { declare(parent) { params extends: base } }].each do |declaration|
        error = _(declaration).must_raise ArgumentError
        _(error.message).must_match(/already has params/)
      end
      _(parent.params_schema.param_names).must_equal [:a]
    end

    it "without a declaration, the schema is empty" do
      _(declare.params_schema.param_names).must_equal []
      _(declare { def run = 1 }.call(a: 1).value).must_equal 1
    end
  end


  describe "readers" do
    let(:parent) do
      declare do
        def before = "before #{super}"

        params do
          optional :before, :string
          optional :after, :string
          optional :other, :string
        end

        def after = "after #{super}"
      end
    end

    it "can be overridden in the class body, before or after, and reached with super" do
      action = parent.new(before: "x", after: "y")

      _([action.before, action.after]).must_equal ["before x", "after y"]
    end

    it "a subclass that adds a param keeps the parent's overrides" do
      child = declare(parent) { params { optional :new, :string } }

      _(child.new(before: "x", new: "z").then { |action| [action.before, action.new] }).must_equal ["before x", "z"]
    end

    it "a param redeclared with a default keeps the parent's override" do
      base = declare do
        params { optional :scope, :object }

        def scope = @scope ||= super

        # filtra, como faz uma busca
        def run
          @scope = scope.select(&:even?)
          scope
        end
      end
      child = declare(base) { params { optional :scope, :object, default: -> { [1, 2, 3, 4] } } }

      _(child.call.value).must_equal [2, 4]
      _(child.call(scope: [5, 6]).value).must_equal [6]
    end

    it "a redeclared param is read with its new definition, in the same class or in a subclass" do
      same = declare do
        params { optional :a, :string }
        params { optional :a, :integer }
      end
      child = declare(parent) { params { optional :other, :integer } }

      _([same.new(a: "1").a, child.new(other: "1").other]).must_equal [1, 1]
    end

    it "have no writer" do
      _(parent.new.respond_to?(:other=)).must_equal false
      _(parent.new.respond_to?(:other=, true)).must_equal false
    end

    it "a param that failed reads as nil" do
      _(declare { params { optional :a, :integer } }.new(a: "x").a).must_be_nil
    end
  end


  describe "names" do
    it "raises for the name of a method of the action, public or private" do
      names = %i[
        errors run call call! valid? class metadata key? failed? to_h method hash
        initialize run_validations! build_result method_missing
      ]

      names.each do |name|
        error = _(-> { declare { params { optional name, :string } } }).must_raise ArgumentError
        _(error.message).must_match(/params with the name of a method of Actions::Action: \[:?"?#{Regexp.escape(name)}/)
      end
    end

    it "raises when the param comes from extends: or includes:" do
      schema = Class.new(Params::Schema) { optional :errors, :string }
      errors_concern = concern { optional :errors, :string }

      _(-> { declare { params extends: schema } }).must_raise ArgumentError
      _(-> { declare { params includes: errors_concern } }).must_raise ArgumentError
    end

    it "raises for the name of a method of an intermediate class, public or private" do
      base = declare do
        def logger = :logger

        private

        def notify = nil
      end

      %i[logger notify].each do |name|
        error = _(-> { declare(base) { params { optional name, :string } } }).must_raise ArgumentError
        _(error.message).must_match(/params with the name of a method of .+: \[:#{name}\]/)
      end
    end

    # XXX: um `def` solto em um script vira um método privado de Object
    it "a private method of Object gets a reader" do
      Object.class_eval do
        private def actions_params_test_helper = "from Object"
      end
      action = declare(declare) { params { optional :actions_params_test_helper, :string } }

      _(action.new(actions_params_test_helper: "x").actions_params_test_helper).must_equal "x"
    ensure
      Object.remove_method(:actions_params_test_helper)
    end

    it "the private methods of every object, like format, get a reader" do
      action = declare do
        params do
          optional :format, :string
          optional :test, :string
        end
      end.new(format: "pdf", test: "x")

      _([action.format, action.test]).must_equal %w[pdf x]
    end
  end

end
