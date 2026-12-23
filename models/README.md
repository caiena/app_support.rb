# Models

Biblioteca para escrever models sem banco de dados, com quase a mesma API do ActiveRecord: atributos com tipos, enums,
associações, validações e JSON.

- **Para os dados que não são uma tabela:** a resposta de uma API, estatísticas, um valor com várias partes.
- **Tolerante:** converte como o Rails e ignora atributos desconhecidos. Um campo a mais na resposta de uma API não
  quebra quem a consome.
- **Não conhece nada da aplicação que a usa**, nem o Rails, o ActiveRecord ou as nossas outras bibliotecas. Só depende
  de `activemodel`, `activesupport` e `zeitwerk`.

## Exemplo

```ruby
class Author < Models::Model
  attribute :id, :integer
  attribute :name, :string
end

class Book < Models::Model
  attribute :id, :integer
  attribute :title, :string
  attribute :pages, :integer
  attribute :tags, default: []

  enum :state, { available: "available", lent: "lent" }

  belongs_to :author
  has_many :sequels, class_name: "Book"

  validates :title, presence: true
end

book = Book.new(
  "id" => "1", "title" => "Iracema", "state" => "lent", "publisher" => "x",
  "author" => { "name" => "José de Alencar" }, "sequels" => [{ "title" => "Ubirajara" }]
)

book.id                  # => 1
book.lent?               # => true
book.author.name         # => "José de Alencar"
book.sequels.first.title # => "Ubirajara"
book.valid?              # => true
book.as_json             # => { "id" => 1, "title" => "Iracema", "pages" => nil, "tags" => [], "state" => "lent" }
```

## Atributos

São os do ActiveModel, com [os tipos dele](https://api.rubyonrails.org/classes/ActiveModel/Type.html):

```ruby
book = Book.new(title: "Iracema", pages: "abc")

book.pages                              # => 0
[book.title?, book.pages?, book.state?] # => [true, true, false]
[book[:title], book[:other]]            # => ["Iracema", nil]
[book.key?(:pages), book.key?(:author)] # => [true, false]
book.slice(:title, :pages)              # => { "title" => "Iracema", "pages" => 0 }
book.values_at(:title, :pages)          # => ["Iracema", 0]
```

- **`new`** recebe um Hash, com chaves string ou symbol, ou `nil`. Usa todo método público de escrita, inclusive os que
  não são de um atributo, e ignora o resto. **`assign_attributes` e `from_json` não ignoram:** um nome desconhecido
  levanta `ActiveModel::UnknownAttributeError`.
- **`title?`** diz se o valor está presente. `0` está, ao contrário do ActiveRecord.
- **`self[:nome]`** chama qualquer método público com esse nome, e não só os leitores. Não use com um nome que veio de
  uma requisição.
- **`key?`** diz se existe um atributo com esse nome, mesmo que sem valor. Associações não são atributos.

### `default:`

```ruby
class Shelf < Models::Model
  attribute :books, default: []
  attribute :code, :string, default: -> { SecureRandom.hex }
end

Shelf.new.books << "Iracema"
Shelf.new.books # => []
```

**Cada instância tem a sua cópia de um Array ou de um Hash**, inclusive do que está dentro dele. No ActiveModel, todas
usariam o mesmo objeto. Qualquer outro objeto que possa ser alterado, ou um Array de registros, precisa de uma lambda,
que roda para cada instância.

### Alterações

```ruby
book = Book.new(title: "Iracema")
book.changes # => { "title" => [nil, "Iracema"] }

book.changes_applied
book.title = "Senhora"
[book.title_changed?, book.title_was] # => [true, "Iracema"]
```

O que `new` recebe já é uma alteração, até alguém chamar `changes_applied`. Alterar um Array ou um Hash sem escrevê-lo,
como em `book.tags << "x"`, não é percebido, nem uma mudança em uma associação.

## Enums

```ruby
class Loan < Models::Model
  enum :status, { open: "o", closed: "c" }
end

loan = Loan.new(status: :open)
loan.status                       # => "o"
[loan.open?, loan.closed?]        # => [true, false]
loan.closed!                      # => "c"
loan.status                       # => "c"
Loan.statuses                     # => { "open" => "o", "closed" => "c" }
Loan.new(status: "c").closed?     # => true
Loan.new(status: "other").status  # => nil
```

- **O leitor retorna o valor.** No ActiveRecord, retorna a chave. Prefira os dois iguais.
- A escrita aceita uma chave ou um valor. **Um valor desconhecido vira `nil`**, sem um erro.
- `closed!` só altera o atributo.
- O enum é declarado com um Hash. Outras opções, como `default:` e `prefix:`, são aceitas, mas não têm efeito.
- `Loan.human_enum_name(:status, :open)` retorna o texto em `activerecord.enums.loan.status.open`, ou `nil` se ele não
  existir. Em um módulo, o nome é o da classe com `/`: `activerecord.enums.library/loan.status.open`.

## Associações

```ruby
class Attachment < Models::Model
  attribute :type, :string
  attribute :url, :string

  def self.build(attrs = {})
    attrs = attrs.with_indifferent_access
    (attrs[:type] == "image" ? Image : self).new(attrs)
  end
end

class Image < Attachment; end

class Article < Models::Model
  attribute :editor_id, :integer

  belongs_to :editor, class_name: "Author"
  has_one :cover, class_name: "Attachment"
  has_many :attachments

  alias_association :files, :attachments
end

article = Article.new(editor: { id: 5, name: "Ana" }, attachments: [{ type: "image" }, Attachment.new(type: "pdf")])

article.attachments.map(&:class)           # => [Image, Attachment]
article.files.equal?(article.attachments)  # => true
article.cover                              # => nil
article.editor_id                          # => nil
article.as_json                            # => { "editor_id" => nil }
article.as_json(include: { editor: { only: :name } }) # => { "editor_id" => nil, "editor" => { "name" => "Ana" } }
```

| Escrita | `belongs_to` e `has_one` | `has_many` |
|---|---|---|
| `nil` | `nil` | `[]` |
| uma instância da classe, ou de uma subclasse | ela mesma | `ArgumentError` |
| um Hash | `new` com ele | `ArgumentError` |
| um Array | `new` com ele | cada item que ainda não é uma instância é convertido |

- **`belongs_to` e `has_one` são iguais.** Os dois nomes só servem para descrever os dados.
- **Um Array só com instâncias é usado como está**, sem uma cópia. Nos outros casos, o Array é novo.
- **`class_name:`** é um texto, resolvido a cada escrita. Sem ele, a classe vem do nome da associação, no singular. Pode
  ser qualquer classe: o que não é uma instância dela vai para o seu `new`.
- **`build`**, quando existe em um model, é usado por `has_many` no lugar de `new`, e serve para escolher a subclasse de
  cada item. **`belongs_to` e `has_one` não o usam.**
- **`foreign_key:`** é aceito, mas não tem efeito. A associação e a chave estrangeira são independentes: escrever uma
  não altera a outra.
- O JSON só tem as associações pedidas em `include:`.

## Comparação

```ruby
[Book.new(id: 1) == Book.new(id: 1), Book.new == Book.new] # => [true, false]
[Book.new(id: 1), Book.new(id: 1), Book.new(id: 2)].uniq.size # => 2
```

Dois models são iguais quando têm a mesma classe e o mesmo `id`, mesmo que os outros atributos sejam diferentes. Sem um
`id`, ou em um model que não tem esse atributo, cada um só é igual a si mesmo. Vale também para `uniq`, `-`, `&` e as
chaves de um Hash. Não altere o `id` de um model que é a chave de um.

## Limites

- **Não há persistência:** não existem `save`, `find` nem callbacks, e `persisted?` é sempre `false`. Por isso,
  `to_param` é `nil`.
- `valid?` não valida as associações.
- **`dup` não é uma cópia completa.** Escrever um atributo em uma cópia não altera a outra, mas as associações continuam
  sendo os mesmos objetos. Um Array, um Hash e o que está dentro deles também podem ser os mesmos. Em vez de alterar um,
  escreva um novo:

```ruby
book = Book.new(tags: ["a"])
copy = book.dup
copy.tags << "b"
book.tags # => ["a", "b"]

copy.tags += ["c"]
[book.tags, copy.tags] # => [["a", "b"], ["a", "b", "c"]]
```

## Diferenças para o ActiveRecord e para a Params

| | ActiveRecord | `Models::Model` | [Params](../params/README.md) |
|---|---|---|---|
| Serve para | uma tabela | dados em memória | a entrada de uma requisição ou de uma action |
| Atributos | vêm do banco | `attribute` | `required` e `optional` |
| Tipos | converte: `"abc"` vira `0` | converte, igual | estritos: `"abc"` é um erro |
| Nome desconhecido | levanta um erro | é ignorado por `new` | é ignorado |
| Ausente ou `nil` | não diferencia | não diferencia | diferencia |
| Valor desconhecido em um enum | levanta um erro | vira `nil` | é um erro de validação, com `in:` |
| Escrita | sim | sim | não |
| Associações | consultam o banco | convertem um Hash | `:hash` e `:array`, com um bloco ou `schema:` |

## Carga

Quem carrega a gem é o Bundler. Ela não é recarregada em desenvolvimento: depois de alterá-la, reinicie a aplicação
(@see [o README da família](../README.md#carga)).
