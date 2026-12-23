# Actions

Biblioteca para escrever operações de negócio: uma classe por operação, com parâmetros declarados, validações e um
resultado que diz se deu certo.

- **Os parâmetros usam a DSL da [Params](../params/README.md)**, com tipos estritos e valores padrão.
- **Todos os erros de uma vez**, em um `ActiveModel::Errors`: os dos parâmetros e os das regras da action.
- **Um model pode expor suas actions** como métodos.
- **Não conhece nada da aplicação que a usa**, nem o Rails ou o ActiveRecord. Só depende da Params, de `activemodel`, de
  `activesupport` e de `zeitwerk`.

## Exemplo

```ruby
class Book < ActiveRecord::Base
  include Actions::Actor

  has_many :loans

  action :lend, class_name: "LendBookAction", as: :book
end

class Loan < ActiveRecord::Base
  belongs_to :book

  validates :reader, exclusion: { in: ["blocked"] }
end

class LendBookAction < Actions::Action
  params do
    required :book, :object, class_name: "Book"
    required :reader, :string
    optional :days, :integer, default: 7, greater_than: 0
  end

  validate :book_is_available, if: :book

  def run
    loan = book.loans.create(reader: reader, days: days)
    errors.merge! loan.errors
    loan
  end

  private

  def book_is_available
    errors.add(:book, :lent) if book.loans.exists?(returned_at: nil)
  end
end

book = Book.create!(title: "Macunaíma")

result = LendBookAction.call(book: book, reader: "Ana") # ou book.lend(reader: "Ana")
result.ok?         # => true
result.value.days  # => 7

result = book.lend(days: 0)
result.err?           # => true
result.value          # => nil
result.errors_as_json # => { reader: [{ error: :missing }], days: [{ error: :greater_than, value: 0, count: 0 }], book: [{ error: :lent }] }
```

**Dentro de uma subclasse de `Thor` ou de `Abilities::Role`, escreva `::Actions`.** Lá, `Actions` é outro módulo, do Thor
ou do CanCanCan.

## Parâmetros

```ruby
module Paginated
  extend Params::Concern

  optional :page, :integer, default: 1
end

class ListAction < Actions::Action
  params includes: Paginated do
    optional :q, :string
  end
end

class ListLoansAction < ListAction
  params do
    optional :late, :boolean, default: false
  end

  def q
    super&.strip
  end
end

action = ListLoansAction.new("q" => " ana ", "other" => 1)
[action.q, action.page, action.late]    # => ["ana", 1, false]
[action.key?(:q), action.key?(:page)]   # => [true, false]
action.to_h                             # => { q: " ana ", page: 1, late: false }
ListLoansAction.params_schema.param_names # => [:page, :q, :late]
```

- **`params`** aceita um bloco, `includes:` e `extends:`, como `Params::Schema.compose`. Chamar de novo, ou em uma
  subclasse, soma aos parâmetros que já existem, sem alterar a classe pai. Por isso, `extends:` só vale na primeira
  declaração.
- **`new`, `call` e `call!`** recebem um Hash, com chaves string ou symbol, ou argumentos nomeados. Chaves desconhecidas
  são ignoradas.
- **`nil` é um valor:** só é aceito com `null: true`, e um `default:` não o substitui. `key?` diz se o parâmetro foi
  enviado.
- **`to_h`** retorna só os parâmetros enviados ou com `default:`, com chaves symbol, como em um schema da Params. **Não
  passa pelos leitores da action:** no exemplo, `q` é o texto recebido, e não o do leitor redefinido. Um parâmetro com
  `internal: true` fica de fora.
- **Cada parâmetro ganha um leitor**, que pode ser redefinido e alcançado com `super`. Não há como escrever em um
  parâmetro: para um estado da execução, use uma variável de instância ou um `attr_accessor`.
- **Redeclarar um parâmetro herdado** troca a sua definição, mas mantém o leitor que a classe pai redefiniu.
- **Um módulo que redefine o leitor de um parâmetro novo na classe** precisa ser incluído depois de `params`. Antes,
  fica atrás do leitor e é ignorado. Para um parâmetro herdado, a ordem não importa.
- **Um leitor tornado privado** é lido como `nil` por `validates`. Declare a validação em `params`, ou use `validate`.
- **Declare os parâmetros de uma classe antes de criar suas subclasses.** Uma que já declarou os seus não recebe os
  novos do pai.
- **Um parâmetro novo não pode ter o nome de um método que a classe pai já tem**, seja da biblioteca, como `errors`, ou
  de uma classe base da aplicação: levanta `ArgumentError` na carga da classe. Métodos privados que todo objeto tem,
  como `format`, podem.
- **De um concern vêm os parâmetros e as regras.** Outros métodos dele ficam no schema, e não na action.

## Validação

`valid?` junta em `errors` os erros dos parâmetros e os das validações da action (`validates` e `validate`), sem
executar nada. `call` e `call!` validam antes de chamar `run`. Quem só valida lê os erros em `errors_as_json`, o mesmo
mapa do [Result](#result).

**As regras da action rodam mesmo quando um parâmetro falhou.** Proteja com `failed?` a que precisa de um valor válido:

```ruby
class ReserveAction < Actions::Action
  params do
    required :from, :date
    required :to, :date
  end

  validate :period, unless: -> { failed?(:from) || failed?(:to) }

  def period
    errors.add(:to, :before_from) if to < from
  end
end

ReserveAction.new(from: "2026-01-02", to: "2026-01-01").valid? # => false

action = ReserveAction.new(from: "2026-01-02", to: "x")
action.valid?
action.errors.details # => { to: [{ error: :invalid, type: :date, value: "x" }] }
```

**`if: :from` só basta quando o valor não pôde ser convertido**, porque então o parâmetro é `nil`. Um valor recusado por
uma validação chega à regra, e um array inválido pode chegar com alguns itens:

| Declarado | Enviado | O que a regra lê |
|---|---|---|
| `:array, of: :integer` | `"x"` | `nil` |
| `:string, in: %w[a b]` | `"z"` | `"z"` |
| `:array, of: :integer` | `[1, "x"]` | `[1, nil]` |
| `:array, of: :integer, presence: true` | `[]` | `[]` |

**Um parâmetro opcional que não veio é `nil`, mas não falhou:** `failed?` é `false`. A regra que o usa precisa também do
seu `if:`, como em `validate :period, if: :to, unless: -> { failed?(:to) }`. O mesmo vale para um `nil` aceito por
`null: true`.

**`failed?` considera também os erros que outras regras deram ao mesmo parâmetro.** Uma segunda regra sobre ele é pulada
quando a primeira falha. Se as duas precisam rodar, escreva uma condição que só olhe o valor:

```ruby
class DiscardBooksAction < Actions::Action
  params do
    required :ids, :array, of: :integer, presence: true
  end

  validate :ids_are_unique, unless: -> { failed?(:ids) }
  validate :books_exist, if: :ids_parsed? # com `failed?(:ids)`, não rodaria para ids repetidos

  private

  def ids_parsed?
    ids.present? && ids.none?(&:nil?)
  end

  def ids_are_unique
    errors.add(:ids, :repeated) if ids.uniq != ids
  end

  def books_exist
    errors.add(:ids, :not_found) if Book.where(id: ids).count < ids.uniq.size
  end
end

DiscardBooksAction.new(ids: [0, 0]).tap(&:valid?).errors.details   # => { ids: [{ error: :repeated }, { error: :not_found }] }
DiscardBooksAction.new(ids: [0, "x"]).tap(&:valid?).errors.details # => { "ids[1]": [{ error: :invalid, type: :integer, value: "x" }] }
```

**Prefira declarar em `params` as validações de um só parâmetro.** `validates :from, presence: true` daria um segundo
erro a um parâmetro que não veio.

### Linhas de um array

```ruby
class ImportShelvesAction < Actions::Action
  params do
    required :max_floor, :integer
    required :rows, :array do
      required :floor, :integer
    end
  end

  validate :floors_exist, unless: -> { failed?(:max_floor) || failed?(:rows) }

  def floors_exist
    rows.each_with_index do |row, index|
      errors.add("[#{index}].floor", :too_high) if row[:floor] > max_floor
    end
  end
end

ImportShelvesAction.call(max_floor: 2, rows: [{ floor: 1 }, {}]).errors.attribute_names           # => [:"rows[1].floor"]
ImportShelvesAction.call(max_floor: 2, rows: [{ floor: 1 }, { floor: 3 }]).errors.attribute_names # => [:"[1].floor"]
```

- **Uma regra que lê as linhas precisa de `failed?` para cada parâmetro que usa.** `if: :rows` não basta: uma linha
  inválida continua no array, com `nil` ou sem a chave, e aqui a comparação levantaria uma exceção. `failed?(:rows)`
  considera também os erros de dentro das linhas.
- **O caminho de um erro pode ter dois estilos:**
  - `rows[1].floor`, com o nome do parâmetro: os erros da biblioteca, quando uma linha não segue o que foi declarado;
  - o que a action escolher: os das suas regras e os copiados de um registro. `[1].floor` é o formato de uma requisição
    cujo corpo é um array ([Params](../params/doc/errors.md#caminhos)): use-o em uma action que atende a uma delas. Nos
    outros casos, prefira o nome do parâmetro, para ter um estilo só.
- `failed?(:rows)` não encontra um erro em `[1].floor`.
- Se o controller declara as mesmas linhas, uma inválida é recusada por ele, e o cliente nunca vê o primeiro estilo
  vindo da action.

### Mensagens

A biblioteca só fornece códigos. Quem usa as mensagens (`errors[:reader]`, `full_messages`) precisa de um texto para
cada um, inclusive para `missing`, que não existe no Rails. Todos os erros são da action, também os dos parâmetros,
então a mensagem é procurada primeiro no nome dela, e depois em `errors.messages`:

```yaml
pt-BR:
  activemodel:
    errors:
      models:
        lend_book_action: # ou library/lend_book_action, em um módulo
          attributes:
            reader:
              missing: precisa ser informado
  errors:
    messages:
      missing: não foi informado
```

**Montar a mensagem de um erro chama o leitor do parâmetro na action.** Um leitor redefinido precisa aceitar um
parâmetro que não veio, que é `nil`, e um que falhou, com qualquer dos valores [da tabela](#validação). Com
`super.strip` no lugar de `super&.strip`, ou com `OPTIONS.fetch(super)` e um valor fora das opções, `full_messages`
levantaria uma exceção. Os códigos e o `errors_as_json` não dependem disso.

## Execução e erros

`run` sinaliza uma falha em `errors`, com `errors.add` ou `errors.merge!`. Se terminar com algum erro, a action falhou.

| | Sucesso | A validação falhou | `run` terminou com erros |
|---|---|---|---|
| `call` | `Result` | `Result` com `err?` | `Result` com `err?` |
| `call!` | `Result` | levanta `Actions::InvalidError` | levanta `Actions::RunError` |

- Os dois erros herdam de `Actions::Error` e têm o `result`.
- A mensagem deles só tem a classe, os atributos e os códigos. Os valores ficam de fora, porque ela vai para os logs.
- **Qualquer outra exceção passa direto**, inclusive a do `call!` de outra action, chamada dentro de `run`.

```ruby
begin
  LendBookAction.call!(book: book, reader: 1)
rescue Actions::Error => error
  error.class  # => Actions::InvalidError
  error.message # => "LendBookAction: reader invalid, book lent"
end
```

### Result

- `ok?` e `err?`.
- `value`: o retorno de `run`. Sempre `nil` em uma falha.
- `errors`: um `ActiveModel::Errors`.
- `errors_as_json`: um mapa de atributo para uma lista de `{ error: código, ...detalhes }`.
- `metadata`: um Hash com o que a action quiser informar além do valor, como em `metadata[:total] = 10`.

**Use cada instância uma vez só.** O Result lê os `errors` e o `metadata` da própria action, então chamar `call` ou
`valid?` de novo na mesma instância altera o Result anterior. `call` e `call!` da classe criam sempre uma nova.

## Transações

A biblioteca não abre transações: nem toda action grava. A que precisa abre a sua, **sempre com `requires_new: true`**:

```ruby
class RegisterBookAction < Actions::Action
  params do
    required :title, :string
    required :reader, :string
  end

  def run
    book = Book.new(title: title)

    ActiveRecord::Base.transaction(requires_new: true) do
      book.save!
      result = book.lend(reader: reader)

      if result.err?
        errors.merge! result.errors
        raise ActiveRecord::Rollback
      end
    end

    book
  end
end

RegisterBookAction.call(title: "Iracema", reader: "blocked").errors.details # => { reader: [{ error: :exclusion, value: "blocked" }] }
Book.exists?(title: "Iracema") # => false
```

**Por quê:** uma action pode ser chamada dentro da transação de outra. Sem `requires_new: true`, o bloco de dentro não
tem um savepoint: o Rails engole o `ActiveRecord::Rollback` no fim dele e não desfaz nada. Se quem chamou seguir em
frente, o que a action gravou antes de falhar é salvo.

## Em um model: `Actor`

```ruby
class Shelf < ActiveRecord::Base
  include Actions::Actor

  action :rename, class_name: "RenameShelfAction", as: :shelf
  action :search, class_name: "SearchShelvesAction", as: :scope, on: :class
  action :label,  class_name: "LabelAction", args: ->(shelf) { { text: shelf.name } }
end

class RenameShelfAction < Actions::Action
  params do
    required :shelf, :object, class_name: "Shelf"
    required :name, :string
  end

  def run
    shelf.update(name: name)
    errors.merge! shelf.errors
    shelf
  end
end

class SearchShelvesAction < Actions::Action
  params do
    required :scope, :object, class_name: "ActiveRecord::Relation"
    required :q, :string
  end

  def run
    scope.where("name ILIKE ?", "%#{q}%")
  end
end

class LabelAction < Actions::Action
  params { required :text, :string }

  def run
    text.upcase
  end
end

shelf = Shelf.create!(name: "Poesia", floor: 1)

shelf.rename!(name: "Poesia brasileira").value.name       # => "Poesia brasileira"
shelf.label.value                                         # => "POESIA BRASILEIRA"
Shelf.search(q: "poesia").value.to_a                      # => [shelf]
Shelf.where(floor: 2).search(q: "poesia").value.to_a      # => []
```

- `action :rename` define `rename`, que usa `call`, e `rename!`, que usa `call!`.
- **`on:`** é `:instance`, o padrão, ou `:class`.
- **`as:`** é o parâmetro que recebe o registro. Em `on: :class`, recebe a relation: a de `where(...)` ou da associação
  em que o método foi chamado, ou todos os registros. Enquanto a action roda, as consultas a esse model ficam dentro
  dessa relation, como em qualquer método de classe do ActiveRecord.
- **`args:`** é para os outros casos: uma lambda que recebe o registro, ou a classe, e retorna os parâmetros.
- O que o model envia sempre vence os argumentos de quem chamou. Um `nil` no lugar deles equivale a nenhum.
- **Um parâmetro enviado pelo model que a action não declara levanta `ArgumentError`** no uso. Ignorado, um `as:` errado
  faria uma busca retornar todos os registros. Já os argumentos desconhecidos de quem chamou são ignorados.

## Carga

Quem carrega a gem é o Bundler. Ela não é recarregada em desenvolvimento: depois de alterá-la, reinicie a aplicação
(@see [o README da família](../README.md#carga)).

`class_name:`, em `action` e em um parâmetro, é sempre um texto, resolvido a cada uso: as classes da aplicação podem ser
recarregadas.
