# frozen_string_literal: true

require_relative "test_helper"

# O que o concern usa de um ActionController::Parameters
class ParamsControllerTestParameters
  def initialize(params)
    @params = params
  end

  def to_unsafe_h
    @params.with_indifferent_access
  end
end

describe Params::Controller do

  # Uma classe comum, com só o que o concern usa
  def controller_class(&block)
    Class.new(Struct.new(:action_name, :params)) do
      include Params::Controller

      class_eval(&block) if block
    end
  end

  def request(controller, action_name, params)
    controller.new(action_name, ParamsControllerTestParameters.new(params))
  end

  let(:base) { Class.new(Params::Schema) { optional :locale, :string } }
  let(:paginated) do
    Module.new do
      extend Params::Concern
      optional :page, :integer
    end
  end


  describe ".params_for" do
    it "declares with a block and returns the schema" do
      controller = controller_class
      declared = controller.params_for(:show) { required :id, :integer }

      _(declared.param_names).must_equal [:id]
      _(controller.params_for(:show)).must_be_same_as declared
      _(controller.params_for("show")).must_be_same_as declared
    end

    it "declares with only extends: or only includes:" do
      controller = controller_class
      controller.params_for :show, extends: base
      controller.params_for :index, includes: paginated

      _(controller.params_for(:show).param_names).must_equal [:locale]
      _(controller.params_for(:index).param_names).must_equal [:page]
    end

    it "only looks up when called without any of them" do
      controller = controller_class

      _(controller.params_for(:show)).must_be_nil
      _(controller.params_for(:show, includes: [])).must_be_nil
    end

    it "uses params_base_class as the parent, unless extends: is given" do
      other = Class.new(Params::Schema) { optional :other, :string }
      controller = controller_class
      controller.params_base_class = base
      controller.params_for(:show, includes: [paginated]) { required :id, :integer }
      controller.params_for(:index, extends: other) { required :id, :integer }

      _(controller.params_for(:show).param_names).must_equal [:locale, :page, :id]
      _(controller.params_for(:index).param_names).must_equal [:other, :id]
      _(Class.new(controller).params_base_class).must_equal base
      _(controller_class.params_base_class).must_equal Params::Schema
    end

    it "rejects an :object param at any depth, wherever it comes from" do
      with_object = Class.new(Params::Schema) { optional :author, :object }
      concern = Module.new do
        extend Params::Concern
        optional :authors, :array, of: :object, class_name: "Author"
      end
      controller = controller_class

      [
        -> { controller.params_for(:show) { optional :author, :object } },
        -> { controller.params_for(:show, extends: with_object) },
        -> { controller.params_for(:show, includes: concern) },
        -> { controller.params_for(:show) { optional :rows, :array, schema: with_object } },
        lambda do
          controller.params_for(:show) do
            optional(:a, :hash) { optional(:b, :array) { optional :author, :object } }
          end
        end,
      ].each do |declaration|
        error = _(declaration).must_raise ArgumentError
        _(error.message).must_match(/params_for :show: a request can't carry an :object param/)
      end
      _(controller.params_for(:show)).must_be_nil
    end

    it "accepts a schema that contains itself" do
      node = Class.new(Params::Schema) { optional :name, :string }
      node.optional :children, :array, schema: node
      controller = controller_class
      controller.params_for :create, extends: node

      _(controller.params_for(:create).param_names).must_equal [:name, :children]
    end

    it "the schemas aren't inherited by a subclass" do
      parent = controller_class { params_for(:show) { required :id, :integer } }

      _(Class.new(parent).params_for(:show)).must_be_nil
    end
  end


  describe "#parse_params!" do
    let(:controller) do
      controller_class do
        params_for(:show) { required :id, :integer, greater_than: 0 }
        params_for(:index) { optional :page, :integer }
      end
    end

    it "returns the parsed params of the current action" do
      _(request(controller, "show", id: "3", controller: "people", action: "show").parse_params!).must_equal({ id: 3 })
    end

    it "accepts another action" do
      _(request(controller, "show", page: "2").parse_params!(:index)).must_equal({ page: 2 })
    end

    it "raises Params::InvalidError with the errors" do
      error = _(-> { request(controller, "show", id: "0").parse_params! }).must_raise Params::InvalidError

      _(error.errors_as_json).must_equal({ "id" => [{ error: :greater_than, value: 0, count: 0 }] })
    end

    it "raises ArgumentError when the action has no schema" do
      error = _(-> { request(controller, "update", {}).parse_params! }).must_raise ArgumentError

      _(error.message).must_match(/params not defined for action "update"/)
    end

    it "doesn't change params" do
      instance = request(controller, "show", id: "3", other: { a: 1 })
      instance.parse_params!

      _(instance.params.to_unsafe_h).must_equal({ "id" => "3", "other" => { "a" => 1 } })
    end
  end

end
