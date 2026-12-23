# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "open3"

# Os outros testes rodam com o que o Minitest e as outras suítes carregam. Aqui a gem está em outro processo, só com as
# suas dependências: a falta de um `require`, ou uma referência a algo de uma aplicação, quebra este teste.
describe Models do

  let(:script) do
    <<~RUBY
      require "json"
      require "models"
      require "models"

      Zeitwerk::Loader.eager_load_all

      I18n.backend.store_translations(:en, activerecord: { enums: { book: { state: { lent: "On loan" } } } })

      class Author < Models::Model
        attribute :name, :string
      end

      class Book < Models::Model
        attribute :id, :integer
        attribute :title, :string
        attribute :tags, default: []

        enum :state, { lent: "l", available: "a" }

        belongs_to :author
        has_many :sequels, class_name: "Book"
      end

      data = { id: "1", title: "Iracema", state: :lent, author: { name: "José" }, sequels: [{ id: 2 }], other: 1 }
      book = Book.new(data)
      book.tags << "novel"

      result = {
        json: book.as_json(include: { author: {}, sequels: { only: :id } }),
        predicates: [book.lent?, book.available?, book.title?],
        state: Book.human_enum_name(:state, :lent),
        unique: [book, Book.new(id: 1), Book.new].uniq.size,
        tags: Book.new.tags
      }

      $stdout.write JSON.generate(
        gems: %i[Abilities Actions Models Params].select { |name| Object.const_defined?(name) },
        rails: !defined?(Rails).nil?,
        active_record: !defined?(ActiveRecord).nil?,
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
        "gems" => ["Models"],
        "rails" => false,
        "active_record" => false,
        "result" => {
          "json" => {
            "id" => 1,
            "title" => "Iracema",
            "tags" => ["novel"],
            "state" => "l",
            "author" => { "name" => "José" },
            "sequels" => [{ "id" => 2 }],
          },
          "predicates" => [true, false, true],
          "state" => "On loan",
          "unique" => 2,
          "tags" => [],
        },
      }
    )
  end

end
