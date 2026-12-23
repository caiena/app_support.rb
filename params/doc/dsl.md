# DSL

## Macros

```ruby
class PersonParams < Params::Schema
  required :name, :string, presence: true         # a chave precisa ser enviada
  optional :nickname, :string                     # a chave pode faltar
  param :email, :string, required: { if: -> { nickname.blank? } } # a base das duas acima

  validates :nickname, length: { maximum: 20 }, allow_nil: true   # regra da classe
  validate :check_nickname                                        # método ou bloco

  def check_nickname
    errors.add(:nickname, :same_as_name) if nickname.present? && nickname == name
  end
end

PersonParams.parse(name: "Ana").errors.details                  # => { email: [{ error: :missing }] }
PersonParams.parse(name: "Ana", nickname: "Ana").errors.details # => { nickname: [{ error: :same_as_name }] }
```

- `required` e `optional` são as preferidas. `param` é para quando `required:` depende de uma condição, e sem essa opção
  o parâmetro é opcional.
- Redefinir um parâmetro substitui a definição anterior, inclusive a herdada, e mantém a posição original.
- Um erro de declaração levanta `ArgumentError` na carga da classe.

## Opções

Da biblioteca:

| Opção | O que faz |
|---|---|
| `required:` | só em `param`: `true`, `false`, uma lambda ou `{ if:, unless: }` |
| `null: true` | aceita `null`. `allow_nil: true` é um sinônimo; prefira `null:` |
| `default:` | o valor de um parâmetro opcional que não foi enviado: um valor ou uma lambda |
| `normalize:` | um objeto com `call`, que ajusta o valor convertido antes das validações |
| `of:` | em `:array`, o tipo dos itens |
| `each:` | em `:array` com `of:`, as validações de cada item |
| `schema:` | em `:hash` e `:array`, um `Params::Schema` no lugar do bloco |
| `class_name:` | em `:object`, a classe aceita, como texto (@see [types.md](types.md#objetos)) |
| `type_error:` | código do erro de tipo. O padrão é `:invalid` |
| `internal: true` | valida e deixa ler, mas não devolve em `to_h` |

Formas curtas:

| Opção | Equivale a |
|---|---|
| `greater_than:`, `less_than:`, `greater_than_or_equal_to:`, `less_than_or_equal_to:` | `numericality: { ... }` |
| `in:` | `inclusion: { in: ... }` |

As demais opções vão para o `validates` do Rails como estão: `presence:`, `length:`, `format:`, um validator próprio
(`http_url: true`), e também `if:`, `unless:` e `allow_blank:`, que valem só para as validações, e não para o tipo.

```ruby
class ProductParams < Params::Schema
  optional :price, :decimal, greater_than: 0, less_than: 1000
  optional :size, :string, in: %w[p m g]
  optional :code, :string, format: /\A\d+\z/, allow_blank: true
end

ProductParams.parse(price: "10.5", size: "m").valid? # => true
ProductParams.parse(price: 1000).errors.details      # => { price: [{ error: :less_than, value: 0.1e4, count: 1000 }] }
```

- `:on`, `:except_on` e `:strict` levantam `ArgumentError`: aqui não fariam nada.
- `in:` junto com `inclusion:` também, porque uma anularia a outra.
- `confirmation:` também: ela leria um `<nome>_confirmation` que não é um parâmetro, e passaria sempre.

**Para uma confirmação**, declare os dois parâmetros e compare com `validate`:

```ruby
class PasswordParams < Params::Schema
  required :password, :string, presence: true
  required :password_confirmation, :string

  validate do
    next if failed?(:password) || failed?(:password_confirmation)

    errors.add(:password_confirmation, :confirmation) if password_confirmation != password
  end
end

PasswordParams.parse(password: "a", password_confirmation: "b").errors.details # => { password_confirmation: [{ error: :confirmation }] }
```

**Um limite que depende de outro parâmetro** precisa de um `validate`. O Rails aceita `greater_than: :min`, mas levanta
uma exceção quando `min` não foi enviado, e a resposta seria um 500:

```ruby
class PriceRangeParams < Params::Schema
  optional :min, :decimal
  optional :max, :decimal

  validate do
    errors.add(:max, :less_than_min) if min && max && max < min
  end
end

PriceRangeParams.parse(max: 1).valid?                  # => true
PriceRangeParams.parse(min: 2, max: 1).errors.details  # => { max: [{ error: :less_than_min }] }
```

## Vazios

| Enviado | Padrão | Com `null: true` |
|---|---|---|
| a chave não veio | `missing`, se obrigatório | `missing`, se obrigatório |
| `null` | erro `blank` | `nil` |
| `""` | erro `blank` | `nil` |
| `""` em `:array` ou `:hash` | `[]` ou `{}` | `nil` |

Em `:object`, só `nil` é vazio.

**`null: true` com `presence: true`** aceita `null` e `""`, mas rejeita um texto só com espaços. As validações de um
parâmetro não rodam quando ele é `nil`:

```ruby
schema = Class.new(Params::Schema) { optional :name, :string, null: true, presence: true }

schema.parse(name: nil).to_h            # => { name: nil }
schema.parse(name: "").to_h             # => { name: nil }
schema.parse(name: "  ").errors.details # => { name: [{ error: :blank }] }
```

## `default:`

Vale só para um parâmetro que **não foi enviado**. Um `null` enviado continua sendo `null`, ou um erro:

```ruby
class NoticeParams < Params::Schema
  optional :title, :string
  optional :notify, :boolean, default: true
  optional :label, :string, null: true, default: -> { title&.upcase }
end

NoticeParams.parse(title: "a").to_h                     # => { title: "a", notify: true, label: "A" }
NoticeParams.parse(notify: false, label: nil).to_h      # => { notify: false, label: nil }
NoticeParams.parse(notify: nil).errors.details          # => { notify: [{ error: :blank }] }
NoticeParams.parse({}).key?(:notify)                    # => false
```

- **`key?` continua dizendo se o parâmetro foi enviado.** É assim que se distingue "limpar" de "não mencionado".
- **Uma lambda** roda na instância, como as condições. Ela vê todos os parâmetros enviados e os padrões declarados antes
  dela. Um que não pôde ser convertido é `nil`, mas um array inválido pode chegar com alguns itens: `[1, "x"]`, em um
  `:array, of: :integer`, é lido como `[1, nil]`. As validações ainda não rodaram, então um valor que elas vão recusar,
  como um fora de `in:`, chega à lambda como foi enviado.
- **Qualquer outro valor** é copiado, então uma instância não altera o da outra. Para um registro do ActiveRecord, use
  uma lambda: a cópia dele é um registro novo, sem o `id`.
- O padrão não é convertido nem passa por `normalize:`, mas as validações do parâmetro valem para ele.
- Em um parâmetro obrigatório, mesmo que por uma condição, levanta `ArgumentError` na carga da classe.

## `normalize:`

Recebe o valor já convertido (em um `:array`, o array inteiro), e o que ele retorna segue para as validações:

```ruby
class TagParams < Params::Schema
  optional :name, :string, normalize: ->(name) { name.strip.presence }, length: { maximum: 5 }
  optional :note, :string, null: true, normalize: ->(note) { note.strip.presence }
  optional :ids, :array, of: :integer, normalize: :uniq.to_proc
end

TagParams.parse(name: " novo ", note: " ", ids: ["1", 1]).to_h # => { name: "novo", note: nil, ids: [1] }
TagParams.parse(name: " ").errors.details                      # => { name: [{ error: :blank }] }
```

- Não é chamado para `nil`, nem quando o parâmetro já falhou.
- **Se retorna `nil`**, vale a regra de `null:`, como na tabela de [vazios](#vazios). Um `""` retornado segue como `""`.
- Retorne um novo valor, sem alterar o recebido, que pode ser o próprio objeto enviado.

## Hashes e arrays

```ruby
class PlaceParams < Params::Schema
  optional :address, :hash do
    required :city, :string, presence: true
  end

  optional :phones, :array, length: { maximum: 3 } do
    required :number, :string
    optional :extension, :string
    validates :extension, presence: true, if: -> { number == "0800" }
  end

  optional :tags, :array, of: :string, presence: true, each: { in: %w[parque praia] }
end

result = PlaceParams.parse(address: {}, phones: [{ number: "0800" }], tags: ["parque", "bar"])
result.errors.details # => { "address.city": [{ error: :missing }], "phones[0].extension": [{ error: :blank }], "tags[1]": [{ error: :inclusion, value: "bar" }] }

PlaceParams.parse(tags: []).errors.details # => { tags: [{ error: :blank }] }
```

- `:hash` precisa de um bloco ou de `schema:`. `:array` precisa de um bloco, de `schema:` ou de `of:`.
- Dentro do bloco vale toda a DSL, e as condições e regras enxergam os parâmetros daquele bloco.
- O bloco cria uma subclasse direta de `Params::Schema`. Ele não herda nada da classe em que está.
- As opções do array valem para o array; as de `each:`, para cada item. `each:` tem suas próprias condições.
- Um item `null` ou `""` em um array com `of:` é um erro `blank`.

## Condições

Um symbol (nome de um método), uma lambda, ou uma lista deles. A lambda roda na instância, e pode recebê-la como
argumento. Em uma lista, todas as de `if:` precisam valer, e nenhuma das de `unless:`. Qualquer outro valor levanta
`ArgumentError` na carga da classe.

```ruby
class AttachmentParams < Params::Schema
  optional :kind, :string
  optional :url, :string, presence: true, if: :link?
  param :file_id, :integer, required: { unless: :link? }
  param :size, :integer, required: ->(params) { params.key?(:file_id) }

  def link?
    kind == "link"
  end
end

AttachmentParams.parse(kind: "link", url: " ").errors.details # => { url: [{ error: :blank }] }
AttachmentParams.parse(file_id: 1).errors.details             # => { size: [{ error: :missing }] }
```

As condições rodam depois da leitura de todos os parâmetros e dos `default:`, então a ordem de declaração não importa.
Um parâmetro que não veio, sem um `default:`, ou que falhou no tipo, é `nil`. A exceção é um array com itens inválidos:
`[1, "x"]`, de inteiros, é lido como `[1, nil]`.

## Ordem de avaliação

1. **Estrutura**, de todos os parâmetros enviados: vazios, tipo, aninhamento e `normalize:`.
2. **Os que não vieram:** primeiro cada `default:`, na ordem de declaração, e depois a obrigatoriedade.
3. **Validações de cada parâmetro**, e depois as de `each:`. Só para os que têm valor, enviado ou de `default:`, e
   nenhum erro até aqui. Em um array com itens inválidos, as de `each:` ainda rodam nos outros itens.
4. **Regras da classe** (`validates`). Rodam mesmo para um parâmetro que não veio. Só são puladas para os que já têm
   erro, um a um: em `validates :a, :b, presence: true`, um erro em `a` não impede a validação de `b`. Uma regra só lê
   parâmetros: `validates :total` sobre um método `total` que não é um parâmetro sempre vê `nil`. Para isso, use
   `validate`.
5. **`validate`**, com métodos e blocos. Rodam sempre: use `failed?(:nome)` se precisar de um valor válido.

Um parâmetro que falhou em uma etapa não ganha outro erro nas seguintes, a não ser em `validate`. Dentro de uma mesma
etapa, todas as validações dele rodam, como no Rails.

```ruby
class RangeParams < Params::Schema
  optional :from, :date
  optional :to, :date

  validate do
    next if failed?(:from) || failed?(:to) || from.nil? || to.nil?

    errors.add(:to, :before_from) if to < from
  end
end

RangeParams.parse(from: "2026-01-02", to: "2026-01-01").errors.details # => { to: [{ error: :before_from }] }
RangeParams.parse(from: "ontem", to: "2026-01-01").errors.details      # => { from: [{ error: :invalid, type: :date, value: "ontem" }] }
```

## `internal:`

Para um parâmetro que interessa a quem recebe a requisição, mas não ao código da action. Ele é validado e pode ser lido
em condições, mas não aparece em `to_h`. Quando o schema é usado dentro de outro (`schema:`), ele é ignorado: nem
validado, nem devolvido.

```ruby
class ListingParams < Params::Schema
  optional :view, :string, in: %w[public admin], internal: true
  optional :page, :integer
end

class ExportParams < Params::Schema
  optional :search, :hash, schema: ListingParams
end

ListingParams.parse(view: "public", page: 1).to_h      # => { page: 1 }
ListingParams.parse(view: "x").valid?                  # => false
ExportParams.parse(search: { view: "x", page: 1 }).to_h # => { search: { page: 1 } }
```

## Leitores

Cada parâmetro ganha um leitor, que pode ser redefinido, inclusive com `super` quando o parâmetro vem da classe pai ou
de um concern. As condições usam o valor redefinido; `to_h` e as validações, o original.

```ruby
module PageParams
  extend Params::Concern

  optional :page, :integer
end

schema = Params::Schema.compose(includes: PageParams) do
  def page
    super || 1
  end
end

schema.parse({}).page # => 1
schema.parse({}).to_h # => {}
```

- **No mesmo módulo ou classe em que o parâmetro é declarado**, redefina o leitor depois da declaração, e com
  `self[:page]`: ali não há um `super`.
- **Um parâmetro declarado dentro de `included do`** pertence à classe, e o leitor dele fica na frente dos concerns.
  Declare direto no módulo.
- **O mesmo vale para um parâmetro declarado no corpo de uma classe com nome:** o leitor dele fica na frente do de um
  concern, mesmo que o `include` venha depois.
- **O leitor substitui um método herdado** de um schema pai com o mesmo nome.

**Nomes que são métodos.** Um parâmetro não ganha um leitor quando já existe um método com esse nome, público ou
privado. É o caso de `format`, `errors`, `method` e `hash`. Leia esses com `self[:nome]`, que sempre funciona, inclusive
nas condições:

```ruby
class DownloadParams < Params::Schema
  optional :format, :string
  param :pages, :string, required: { if: -> { self[:format] == "pdf" } }
end

DownloadParams.parse(format: "pdf").errors.details # => { pages: [{ error: :missing }] }
```

## Concerns

```ruby
module OwnerParams
  extend Params::Concern

  param :owner_id, :integer, required: { if: -> { key?(:owner_type) } }
  param :owner_type, :string, required: { if: -> { key?(:owner_id) } }
end

schema = Params::Schema.compose(includes: OwnerParams) { optional :q, :string }
schema.param_names                        # => [:owner_id, :owner_type, :q]
schema.parse(owner_id: 1).errors.details  # => { owner_type: [{ error: :missing }] }
```

- `param`, `required`, `optional`, `validates` e `validate` são chamados direto no módulo.
- **Qualquer outra macro de classe**, como `validates_with` ou `validates_each`, precisa de um bloco `included do`.
- O resto do `ActiveSupport::Concern` funciona: `class_methods`, e um concern que inclui outro, cujos parâmetros vêm
  antes.
- Incluir em uma classe que não é um `Params::Schema`, ou em um módulo que não é um concern, levanta `ArgumentError`.
  Usar `prepend` também.
