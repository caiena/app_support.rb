# frozen_string_literal: true

require_relative "test_helper"

describe Models::Enums do

  let(:model) do
    Class.new(Models::Model) do
      enum :state, { todo: "to-do", "done" => "done" }
      enum :priority, { low: 0, high: 1 }
    end
  end

  it "is an attribute" do
    _(model.attribute_names).must_equal %w[state priority]
    _(model.new.attributes).must_equal({ "state" => nil, "priority" => nil })
    _(model.new(state: :todo).as_json).must_equal({ "state" => "to-do", "priority" => nil })
  end

  it "accepts a key, as a text or a symbol, or a value" do
    states = [:todo, "todo", "to-do", "done"].map { |value| model.new(state: value).state }
    priorities = [:high, "high", 1].map { |value| model.new(priority: value).priority }

    _(states).must_equal %w[to-do to-do to-do done]
    _(priorities).must_equal [1, 1, 1]
  end

  it "an unknown value becomes nil" do
    instance = model.new(state: "todo", priority: "1")
    instance.state = "other"

    _([instance.state, instance.priority]).must_equal [nil, nil]
    _(model.new(state: nil).state).must_be_nil
  end

  it "has a predicate for each key, and for the attribute" do
    instance = model.new(state: "todo", priority: 0)

    _([instance.todo?, instance.done?, instance.low?, instance.high?]).must_equal [true, false, true, false]
    _([instance.state?, model.new.state?, model.new.todo?]).must_equal [true, false, false]
  end

  it "has a method that sets each key" do
    instance = model.new(state: "todo")

    _(instance.done!).must_equal "done"
    _([instance.state, instance.done?, instance.changed]).must_equal ["done", true, ["state"]]
  end

  it "has all the values in the plural method of the class" do
    _(model.states).must_equal({ "todo" => "to-do", "done" => "done" })
    _([model.states[:todo], model.priorities["high"]]).must_equal ["to-do", 1]
  end

  it "the writer can be redefined in a subclass" do
    child = Class.new(model) do
      def state=(value)
        super(value.to_s.downcase)
      end
    end

    _(child.new(state: "TODO").state).must_equal "to-do"
    _(child.states).must_equal model.states
  end

end
