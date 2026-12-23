# frozen_string_literal: true

require_relative "test_helper"

# Uma action que retorna os parâmetros que recebeu
class ActorTestEchoAction < Actions::Action
  params do
    optional :target, :object
    optional :id, :integer
    optional :q, :string, in: %w[a b]
  end

  def run
    { target: target, id: id, q: q }.compact
  end
end


describe Actions::Actor do
  include ActiveSupport::Testing::ConstantStubbing

  def actor(&block)
    Class.new(Struct.new(:id)) do
      include Actions::Actor

      def self.all = [:all, self]

      class_eval(&block)
    end
  end


  describe "on a plain class" do
    it "defines name and name! as instance methods" do
      model = actor { action :echo, class_name: "ActorTestEchoAction", as: :target }.new(1)

      _(model.echo.value).must_equal({ target: model })
      _(model.echo(q: "a").value).must_equal({ target: model, q: "a" })
      _(model.echo!(q: "a").value).must_equal({ target: model, q: "a" })
      _(model.echo(q: "x").err?).must_equal true
      _(-> { model.echo!(q: "x") }).must_raise Actions::InvalidError
      _(model.class.respond_to?(:echo)).must_equal false
    end

    it "on: :class defines class methods, and as: receives all" do
      model = actor { action :echo, class_name: "ActorTestEchoAction", as: :target, on: :class }

      _(model.echo(q: "a").value).must_equal({ target: [:all, model], q: "a" })
      _(model.echo!.value).must_equal({ target: [:all, model] })
      _(-> { model.echo!(q: "x") }).must_raise Actions::InvalidError
      _(model.new(1).respond_to?(:echo)).must_equal false
    end

    it "args: receives the record or the class" do
      model = actor do
        action :echo, class_name: "ActorTestEchoAction", args: ->(record) { { id: record.id } }
        action :echo_all, class_name: "ActorTestEchoAction", args: ->(klass) { { target: klass } }, on: :class
      end

      _(model.new(7).echo(q: "b").value).must_equal({ id: 7, q: "b" })
      _(model.echo_all.value).must_equal({ target: model })
    end

    it "accepts neither as: nor args:" do
      model = actor { action :echo, class_name: "ActorTestEchoAction" }.new(1)

      _(model.echo("q" => "a").value).must_equal({ q: "a" })
      _(model.echo.value).must_equal({})
    end

    it "what the model sends wins over the caller's arguments, even with string keys" do
      model = actor do
        action :echo, class_name: "ActorTestEchoAction", as: :target
        action :echo_id, class_name: "ActorTestEchoAction", args: ->(record) { { id: record.id } }
        action :echo_all, class_name: "ActorTestEchoAction", as: :target, on: :class
      end
      record = model.new(7)

      ["target", :target].each do |key|
        _(record.echo(key => "other").value).must_equal({ target: record })
        _(model.echo_all!(key => "other").value).must_equal({ target: [:all, model] })
      end
      ["id", :id].each { |key| _(record.echo_id(key => 1).value).must_equal({ id: 7 }) }
    end

    it "nil as the caller's arguments counts as none" do
      model = actor do
        action :echo, class_name: "ActorTestEchoAction", as: :target
        action :plain, class_name: "ActorTestEchoAction", on: :class
      end

      _(model.new(1).echo(nil).value).must_equal({ target: model.new(1) })
      _(model.new(1).echo!(nil).value).must_equal({ target: model.new(1) })
      _(model.plain(nil).value).must_equal({})
    end

    it "raises when the model sends a param that the action doesn't declare, ignoring only the caller's" do
      model = actor do
        action :echo, class_name: "ActorTestEchoAction", as: :targt
        action :echo_all, class_name: "ActorTestEchoAction", as: :targt, on: :class
        action :echo_args, class_name: "ActorTestEchoAction", args: ->(record) { { "id" => record.id, "other" => 1 } }
        action :echo_ok, class_name: "ActorTestEchoAction", as: :target
      end
      record = model.new(7)

      [-> { record.echo }, -> { record.echo! }, -> { model.echo_all }, -> { model.echo_all! }].each do |call|
        error = _(call).must_raise ArgumentError
        _(error.message).must_equal "ActorTestEchoAction doesn't declare the params [:targt]"
      end
      error = _(-> { record.echo_args }).must_raise ArgumentError
      _(error.message).must_match(/\[:other\]/)
      _(record.echo_ok(targt: 1, "other" => 1).value).must_equal({ target: record })
    end

    it "raises for another on:, and for as: together with args:" do
      error = _(-> { actor { action :echo, class_name: "X", on: :collection } }).must_raise ArgumentError
      _(error.message).must_match(/action :echo: on: must be :instance or :class/)

      error = _(-> { actor { action :echo, class_name: "X", as: :a, args: ->(_) { {} } } }).must_raise ArgumentError
      _(error.message).must_match(/action :echo: use either as: or args:/)
    end

    it "class_name: is only resolved on use" do
      model = actor { action :echo, class_name: "ActorTestLateAction" }.new(1)
      _(-> { model.echo }).must_raise NameError

      stub_const(Object, :ActorTestLateAction, ActorTestEchoAction, exists: false) do
        _(model.echo.ok?).must_equal true
      end
    end
  end

end
