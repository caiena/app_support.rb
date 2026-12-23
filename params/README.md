# Params

Biblioteca para declarar, converter e validar parâmetros, sobre o ActiveModel.

- **Uma DSL só**, com as mesmas opções do `validates` do Rails.
- **Tipos estritos:** `"abc"` não vira `0`, e `"banana"` não vira `true`.
- **Diferencia chave ausente de `null`**, o que um PATCH precisa.
- **Erros só com códigos**, no mesmo formato dos erros de um model.
- **Funciona sem controller**, e não conhece nada da aplicação que a usa. Só depende de `activemodel`, `activesupport`,
  `bigdecimal` e `zeitwerk`.

Documentação:

- [doc/dsl.md](doc/dsl.md): macros, opções, condições e ordem de avaliação
- [doc/types.md](doc/types.md): o que cada tipo aceita, e como registrar um novo
- [doc/errors.md](doc/errors.md): formato, códigos e caminhos dos erros

## Exemplo

```ruby
class BookParams < Params::Schema
  required :title, :string, presence: true
  optional :pages, :integer, null: true, greater_than: 0

  optional :authors, :array do
    required :name, :string, presence: true
  end
end

parsed = BookParams.parse("title" => "Macunaíma", "pages" => "180", "extra" => 1)
parsed.valid? # => true
parsed.to_h   # => { title: "Macunaíma", pages: 180 }
parsed.title  # => "Macunaíma"

parsed = BookParams.parse("pages" => 0, "authors" => [{ "name" => " " }])
parsed.valid?         # => false
parsed.errors.details # => { title: [{ error: :missing }], pages: [{ error: :greater_than, value: 0, count: 0 }], "authors[0].name": [{ error: :blank }] }
```

`parse` recebe um Hash com chaves string ou symbol (`nil` equivale a `{}`) e retorna uma instância já validada:

- `valid?`, `invalid?`, `errors`: o resultado. Não validam de novo.
- `to_h`: só os parâmetros declarados que foram enviados ou têm um `default:`, com chaves symbol. O conteúdo só é
  garantido quando `valid?`.
- `self[:nome]` ou o leitor `nome`: o valor de um parâmetro.
- `key?(:nome)`: o parâmetro foi enviado, mesmo que como `null`? Um `default:` não conta.
- `failed?(:nome)`: o parâmetro, ou algo dentro dele, tem algum erro?

Só `parse` cria instâncias: `new` é privado. Não use `dup` em uma instância: o Rails limpa os erros da cópia, e ela
responderia `valid?` com `true`.

## Em um controller

```ruby
class BooksController < ActionController::API
  include Params::Controller

  rescue_from Params::InvalidError do |error|
    render status: :bad_request, json: { code: "bad_request", errors: error.errors_as_json }
  end

  params_for :show do
    required :id, :integer, greater_than: 0
  end

  def show
    data = parse_params!

    render json: { id: data[:id] }
  end
end
```

- `params_for(action)` com um bloco, `extends:` ou `includes:` declara. Sem nenhum deles, retorna o schema declarado, ou
  `nil`.
- `parse_params!` usa o schema da action atual, ou o de outra: `parse_params!(:index)`. Retorna um Hash, ou levanta
  `Params::InvalidError`. Uma action sem schema levanta `ArgumentError`.
- `params_base_class` é a classe pai dos schemas declarados sem `extends:`. O padrão é `Params::Schema`:
  `self.params_base_class = MeuSchemaBase`.
- Os schemas são de cada controller: uma subclasse não herda os do pai.

## Reuso

**Herança**, com uma classe comum ou com `extends:` (uma classe só, que passa a ser a classe pai):

```ruby
class NewBookParams < BookParams
  required :publisher, :string
end

NewBookParams.param_names # => [:title, :pages, :authors, :publisher]
```

**Concerns**, com `include` ou com `includes:` (um concern ou uma lista):

```ruby
module Paginated
  extend Params::Concern

  optional :page, :integer, greater_than: 0

  def first_page?
    page.nil? || page == 1
  end
end

class BookSearchParams < Params::Schema
  include Paginated

  optional :q, :string
end

BookSearchParams.param_names         # => [:page, :q]
BookSearchParams.parse({}).first_page? # => true
```

**Um schema dentro de outro**, com `schema:`:

```ruby
class ShelfParams < Params::Schema
  optional :featured, :hash, schema: BookParams
  optional :books, :array, schema: BookParams
end

ShelfParams.parse(books: [{ title: "Iracema" }]).to_h # => { books: [{ title: "Iracema" }] }
```

**Tudo junto**, com `compose` (é o que `params_for` usa):

```ruby
schema = Params::Schema.compose(extends: BookParams, includes: [Paginated]) do
  optional :shelf_id, :integer
end

schema.param_names # => [:title, :pages, :authors, :page, :shelf_id]
```

A ordem é: a classe pai, cada concern na ordem da lista e, por fim, o bloco. Vale a última definição de um parâmetro ou
método, e `super` chega à anterior, inclusive para o leitor de um parâmetro (@see [doc/dsl.md](doc/dsl.md#leitores)).

## Carga

Quem carrega a gem é o Bundler. Ela não é recarregada em desenvolvimento: depois de alterá-la, reinicie a aplicação
(@see [o README da família](../README.md#carga)).
