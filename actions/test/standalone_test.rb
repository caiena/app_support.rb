# frozen_string_literal: true

require_relative "test_helper"
require "json"
require "open3"

# Os outros testes rodam com o que o Minitest e as outras suítes carregam. Aqui a gem está em outro processo, só com as
# suas dependências: a falta de um `require`, ou uma referência a algo de uma aplicação, quebra este teste.
describe Actions do

  let(:script) do
    <<~RUBY
      require "json"
      require "actions"
      require "actions"

      Zeitwerk::Loader.eager_load_all

      class RenameAction < Actions::Action
        params do
          required :book, :object, class_name: "Book"
          required :title, :string, normalize: ->(title) { title.strip }
          optional :notify, :boolean, default: true
        end

        validates :title, length: { maximum: 10 }

        def run
          metadata[:notify] = notify
          errors.add(:title, :same) if book.title == title
          book.title = title
        end
      end

      Book = Struct.new(:title) do
        include Actions::Actor

        def self.all = [new("Iracema")]

        action :rename, class_name: "RenameAction", as: :book
        action :count, class_name: "CountAction", as: :books, on: :class
      end

      class CountAction < Actions::Action
        params { required :books, :array, of: :object, class_name: "Book" }

        def run = books.size
      end

      book = Book.new("Iracema")
      renamed = book.rename!(title: " Senhora ")
      failure = begin
        book.rename!("title" => "Senhora")
      rescue Actions::RunError => error
        error.message
      end

      $stdout.write JSON.generate(
        gems: %i[Abilities Actions Models Params].select { |name| Object.const_defined?(name) },
        rails: !defined?(Rails).nil?,
        active_record: !defined?(ActiveRecord).nil?,
        value: renamed.value,
        metadata: renamed.metadata,
        title: book.title,
        count: Book.count.value,
        failure: failure,
        errors: RenameAction.call(book: 1, title: "O tempo e o vento").errors_as_json
      )
    RUBY
  end

  it "loads and works without the app" do
    lib = File.expand_path("../lib", __dir__)
    stdout, stderr, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-", stdin_data: script)
    assert status.success?, stderr

    _(JSON.parse(stdout)).must_equal(
      {
        "gems" => %w[Actions Params],
        "rails" => false,
        "active_record" => false,
        "value" => "Senhora",
        "metadata" => { "notify" => true },
        "title" => "Senhora",
        "count" => 1,
        "failure" => "RenameAction: title same",
        "errors" => {
          "book" => [{ "error" => "invalid", "type" => "object", "value" => 1 }],
          "title" => [{ "error" => "too_long", "count" => 10 }],
        },
      }
    )
  end

end
