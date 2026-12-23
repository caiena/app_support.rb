# frozen_string_literal: true

require_relative "test_helper"

describe Abilities::Ability do

  let(:ability_class) do
    Class.new(Abilities::Ability) { self.audiences = %i[public owner admin] }
  end

  let(:nothing) { role { nil } }
  let(:reader) { role { can :read, :book } }
  let(:denier) { role { cannot :read, :book } }
  let(:broken) { role { can(:read, String) { raise ArgumentError, "broken" } } }

  def role(&)
    Abilities::Role.build(&)
  end

  def ability(*roles)
    ability_class.new(roles: roles)
  end


  it "needs the roles" do
    _(proc { Abilities::Ability.new }).must_raise ArgumentError
    _(ability(reader, nothing).roles).must_equal [reader, nothing]
  end


  describe "#can? and #cannot?" do
    it "one role is enough, in any position" do
      [[reader], [reader, nothing], [nothing, reader], [denier, reader], [nothing, reader, denier]].each do |roles|
        _(ability(*roles).can?(:read, :book)).must_equal true
        _(ability(*roles).cannot?(:read, :book)).must_equal false
      end
    end

    it "denies when no role grants" do
      [[], [nothing], [denier, nothing]].each do |roles|
        _(ability(*roles).can?(:read, :book)).must_equal false
        _(ability(*roles).cannot?(:read, :book)).must_equal true
      end
    end

    it "gives the extra arguments to the roles" do
      by_ana = role { can(:read, String) { |_title, name| name == "Ana" } }

      _(ability(nothing, by_ana).can?(:read, "Iracema", nil, "Ana")).must_equal true
      _(ability(nothing, by_ana).can?(:read, "Iracema", nil, "Bia")).must_equal false
      _(ability(nothing, by_ana).cannot?(:read, "Iracema", nil, "Bia")).must_equal true
    end
  end


  describe "#authorize!" do
    def error_of(*roles, args: [:read, :book], **options)
      ability(*roles).authorize!(*args, **options)
      nil
    rescue StandardError => e
      e
    end

    it "is true when a role grants, in any position" do
      [[reader], [denier, reader], [reader, denier], [nothing, denier, reader]].each do |roles|
        _(ability(*roles).authorize!(:read, :book)).must_equal true
      end
    end

    it "raises when no role grants" do
      [[nothing], [denier], [denier, nothing]].each do |roles|
        error = error_of(*roles)

        _(error).must_be_instance_of Abilities::AccessDenied
        _([error.action, error.subject, error.conditions]).must_equal [:read, :book, []]
        _(error.message).must_equal "You are not authorized to access this page."
      end
    end

    it "without roles, is a denial" do
      [ability, ability_class.new(roles: nil)].each do |empty|
        error = _(proc { empty.authorize!(:read, :book) }).must_raise Abilities::AccessDenied

        _([error.message, error.action, error.subject]).must_equal ["Ability has no roles", :read, :book]
      end
    end

    it "gives the other arguments to the roles" do
      _(error_of(nothing, message: "Members only").message).must_equal "Members only"
      _(error_of(nothing, args: [:read, :book, :title]).conditions).must_equal [:title]
    end

    it "goes on to the next role after any error" do
      title_reader = role { can :read, String }

      _(ability(broken, title_reader).authorize!(:read, "Iracema")).must_equal true
    end

    it "raises the error of the first role" do
      _(error_of(broken, nothing, args: [:read, "Iracema"])).must_be_instance_of ArgumentError
      _(error_of(nothing, broken, args: [:read, "Iracema"])).must_be_instance_of Abilities::AccessDenied
    end

    it "doesn't ask the roles after the one that grants" do
      asked = []
      roles = [reader, denier].each_with_index.map do |role, index|
        role.tap { |it| it.define_singleton_method(:authorize!) { |*args| asked << index; super(*args) } } # rubocop:disable Style/Semicolon
      end

      ability(*roles).authorize!(:read, :book)
      _(asked).must_equal [0]
    end
  end


  describe "audiences" do
    let(:guest) { role { audience :public, :all } }
    let(:author) { role { audience :owner, :book } }
    let(:admin) { role { audience :admin, :all } }
    let(:editor) do
      role do
        audience :admin, :all
        revoke_audience :admin, :book
        audience :owner, :book
      end
    end

    it "#audience? is granted by one role, in any position" do
      _(ability(guest, admin).audience?(:admin, :book)).must_equal true
      _(ability(admin, guest).audience?(:admin, :book)).must_equal true
      _(ability(editor, admin).audience?(:admin, :book)).must_equal true
      _(ability(guest, editor).audience?(:admin, :book)).must_equal false
      _(ability.audience?(:public, :book)).must_equal false
    end

    it "#max_audience is the widest level that a role grants" do
      _(ability(guest).max_audience(:book)).must_equal :public
      _(ability(guest, author).max_audience(:book)).must_equal :owner
      _(ability(guest, author).max_audience(:loan)).must_equal :public
      _(ability(author, admin, guest).max_audience(:book)).must_equal :admin
      _([ability(editor).max_audience(:book), ability(editor).max_audience(:loan)]).must_equal %i[owner admin]
    end

    it "#max_audience is the most restricted level without a grant" do
      _(ability.max_audience(:book)).must_equal :public
      _(ability(reader).max_audience(:book)).must_equal :public
      _(ability(role { audience :other, :all }).max_audience(:book)).must_equal :public
    end

    it ".meet_audience is the most restricted of the two" do
      expected = {
        %i[public public] => :public, %i[public owner] => :public, %i[public admin] => :public,
        %i[owner owner] => :owner, %i[owner admin] => :owner, %i[admin admin] => :admin
      }

      expected.each do |(left, right), level|
        _(ability_class.meet_audience(left, right)).must_equal level
        _(ability_class.meet_audience(right, left)).must_equal level
      end
    end

    it "the scale is of each class, and inherited" do
      child = Class.new(ability_class)
      other = Class.new(ability_class) { self.audiences = %i[member staff] }

      _(child.audiences).must_equal %i[public owner admin]
      _(other.new(roles: []).max_audience(:book)).must_equal :member
      _(ability_class.audiences).must_equal %i[public owner admin]
      _(Abilities::Ability.audiences).must_be_nil
    end

    it "without a scale, only max_audience and meet_audience raise" do
      [nil, []].each do |scale|
        without_scale = Class.new(Abilities::Ability) { self.audiences = scale }
        instance = without_scale.new(roles: [admin])

        [-> { instance.max_audience(:book) }, -> { without_scale.meet_audience(:public, :admin) }].each do |call|
          _(_(call).must_raise(RuntimeError).message).must_match(/self\.audiences = /)
        end
        _([instance.audience?(:admin, :book), instance.can?(:read, :book)]).must_equal [true, false]
      end
    end
  end

end
