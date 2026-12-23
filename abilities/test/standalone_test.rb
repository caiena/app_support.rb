# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "open3"

# Os outros testes rodam com o que o Minitest e as outras suítes carregam. Aqui a gem está em outro processo, só com as
# suas dependências: a falta de um `require`, ou uma referência a algo de uma aplicação, quebra este teste.
describe Abilities do

  let(:script) do
    <<~RUBY
      require "json"
      require "abilities"
      require "abilities"

      Zeitwerk::Loader.eager_load_all

      Book = Struct.new(:state)

      reader = Abilities::Role.build do
        can(:show, Book) { |book| book.state == "published" }
        audience :public, :all
      end
      editor = Abilities::Role.build do
        can :manage, Book
        audience :admin, :all
        revoke_audience :admin, Book
        audience :owner, Book
      end

      ability_class = Class.new(Abilities::Ability) { self.audiences = %i[public owner admin] }
      denial = lambda do |ability|
        ability.authorize!(:show, Book.new("draft"))
      rescue Abilities::AccessDenied => e
        [e.message, e.action]
      end

      result = {
        draft: [[reader], [reader, editor]].map do |roles|
          ability_class.new(roles: roles).can?(:show, Book.new("draft"))
        end,
        denials: [[], [reader], [reader, editor]].map { |roles| denial.call(ability_class.new(roles: roles)) },
        audiences: [Book, :loan].map { |subject| ability_class.new(roles: [reader, editor]).max_audience(subject) },
        meet: ability_class.meet_audience(:admin, :owner)
      }

      $stdout.write JSON.generate(
        gems: %i[Abilities Actions Models Params].select { |name| Object.const_defined?(name) },
        rails: !defined?(Rails).nil?,
        active_record: !defined?(ActiveRecord).nil?,
        active_model: !defined?(ActiveModel).nil?,
        result: result
      )
    RUBY
  end

  it "loads and works without the app" do
    lib = File.expand_path("../lib", __dir__)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-", stdin_data: script)
    assert status.success?, stderr

    _(JSON.parse(stdout)).must_equal(
      {
        "gems" => ["Abilities"],
        "rails" => false,
        "active_record" => false,
        "active_model" => false,
        "result" => {
          "draft" => [false, true],
          "denials" => [
            ["Ability has no roles", "show"],
            ["You are not authorized to access this page.", "show"],
            true,
          ],
          "audiences" => %w[owner admin],
          "meet" => "owner",
        },
      }
    )
  end

end
