# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "open3"

# Os outros testes rodam com o que o Minitest e as outras suítes carregam. Aqui a gem está em outro processo, só com as
# suas dependências: a falta de um `require`, ou uma referência a algo de uma aplicação, quebra este teste.
describe Params do

  let(:script) do
    <<~RUBY
      require "json"
      require "params"
      require "params"

      Zeitwerk::Loader.eager_load_all

      module Paginated
        extend Params::Concern

        optional :pages, :array, of: :integer, each: { greater_than: 0 }
      end

      Request = Struct.new(:action_name, :params) { include Params::Controller }

      schema = Request.params_for(:show, includes: Paginated) do
        required :id, :integer, greater_than: 0
        optional :at, :datetime
        optional :rows, :array do
          required :name, :string, presence: true
        end
      end

      raw = { "id" => "1", "at" => "2026-01-02T10:20:30Z", "pages" => ["2"], "rows" => [{ "name" => "Ana" }] }
      raw.define_singleton_method(:to_unsafe_h) { to_h }
      valid = Request.new("show", raw).parse_params!
      invalid = schema.parse("id" => "x", "rows" => [{ "name" => "Ana" }, { "name" => " " }])

      $stdout.write JSON.generate(
        gems: %i[Abilities Actions Models Params].select { |name| Object.const_defined?(name) },
        rails: !defined?(Rails).nil?,
        valid: valid,
        errors: Params::InvalidError.new(invalid.errors).errors_as_json
      )
    RUBY
  end

  it "loads and works without the app" do
    lib = File.expand_path("../lib", __dir__)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-", stdin_data: script)
    assert status.success?, stderr

    _(JSON.parse(stdout)).must_equal(
      {
        "gems" => ["Params"],
        "rails" => false,
        "valid" => {
          "pages" => [2],
          "id" => 1,
          "at" => "2026-01-02T10:20:30+00:00",
          "rows" => [{ "name" => "Ana" }],
        },
        "errors" => {
          "id" => [{ "error" => "invalid", "type" => "integer", "value" => "x" }],
          "rows[1].name" => [{ "error" => "blank" }],
        },
      }
    )
  end

end
