# Tipos

São estritos: um valor que o tipo não aceita é um erro (`invalid`), nunca um palpite. Os vazios (`null` e `""`) são
tratados antes, e não chegam ao tipo (@see [dsl.md](dsl.md#vazios)).

| Tipo | Aceita | Retorna |
|---|---|---|
| `:string` | um texto, sem alterar nada (nem espaços) | `String` |
| `:integer` | um inteiro, ou um texto que o `Integer(texto, 10)` do Ruby aceita | `Integer` |
| `:decimal` | um número finito, ou um texto como `"10"`, `"-1.5"` | `BigDecimal` |
| `:boolean` | `true`, `false`, `1`, `0` e os textos abaixo | `true` ou `false` |
| `:date` | uma `Date`, ou um texto `AAAA-MM-DD` | `Date` |
| `:datetime` | um `DateTime`, um `Time`, ou um texto ISO 8601 com segundos e fuso | `DateTime` |
| `:object` | um objeto Ruby. Nunca vem de uma requisição (@see [Objetos](#objetos)) | o mesmo objeto |
| `:array` | um array. Precisa de um bloco, `schema:` ou `of:` | `Array` |
| `:hash` | um hash. Precisa de um bloco ou `schema:` | `Hash` |

- **`:integer`:** `" 5 "` é 5, `"012"` é 12 e `"1_000"` é 1000. São inválidos `"12abc"`, `"0x1f"`, `"1.0"` e qualquer
  float, inclusive `1.0`.
- **`:decimal`:** o separador é o ponto. São inválidos `"10,5"`, `"1_000"`, `"1e3"` e `"NaN"`.
- **`:boolean`:**
  - verdadeiros: `1 on On ON t true True TRUE T y yes Yes YES Y`;
  - falsos: `0 off Off OFF f false False FALSE F n no No NO N`.
- **`:date`:** a data precisa existir: `"2026-02-31"` é inválida. Um `DateTime` também, porque perderia o horário.
- **`:datetime`:** `"2026-01-02T10:20:30Z"`, `"2026-01-02T10:20:30.5-03:00"`. Sem segundos, sem fuso ou
  com um fuso impossível (`+24:00`) é inválido.
- **Hora do dia:** não há um tipo. Use `:string` com `format:`.

```ruby
schema = Class.new(Params::Schema) do
  optional :quantity, :integer
  optional :price, :decimal
  optional :active, :boolean
  optional :on, :date
end

schema.parse(quantity: " 5 ", price: "1.50", active: "no", on: "2026-01-02").to_h # => { quantity: 5, price: BigDecimal("1.5"), active: false, on: Date.new(2026, 1, 2) }
schema.parse(quantity: 1.0).errors.details # => { quantity: [{ error: :invalid, type: :integer, value: 1.0 }] }
```

## Objetos

`:object` é para quem usa um schema fora de um controller, com valores que já são objetos, como um model:

```ruby
Author = Struct.new(:name)

class PublishParams < Params::Schema
  required :author, :object, class_name: "Author"
  optional :reviewers, :array, of: :object, class_name: "Author"
end

ana = Author.new("Ana")
PublishParams.parse(author: ana).author.equal?(ana)                   # => true
PublishParams.parse(author: "Ana", reviewers: [ana, 1]).errors.details # => { author: [{ error: :invalid, type: :object, value: "Ana" }], "reviewers[1]": [{ error: :invalid, type: :object, value: 1 }] }
```

- **`class_name:`** é um texto, resolvido a cada uso, porque uma aplicação Rails recarrega suas classes. Aceita também
  as subclasses. Sem ele, qualquer objeto é aceito.
- **Só `nil` é vazio.** O objeto nunca é comparado nem consultado, então uma associação do ActiveRecord não é carregada.
  Já uma validação do Rails sobre ele, como `presence:`, chama `blank?` e a carrega: nesse caso, use `validate`.
- **`params_for` levanta `ArgumentError`** se houver um `:object` em qualquer nível do schema.

## Registrar um tipo

Um tipo é um objeto com `cast(value)`, que retorna o valor convertido ou `Params::Types::INVALID`:

```ruby
class HexColorType < Params::Types::Base
  def cast(value)
    value.is_a?(String) && value.match?(/\A#\h{6}\z/) ? value.downcase : Params::Types::INVALID
  end
end

Params::Types.register(:hex_color, HexColorType.new)

schema = Class.new(Params::Schema) { optional :colors, :array, of: :hex_color }
schema.parse(colors: ["#FF0000"]).to_h        # => { colors: ["#ff0000"] }
schema.parse(colors: ["red"]).errors.details  # => { "colors[0]": [{ error: :invalid, type: :hex_color, value: "red" }] }
```

- **Registre no boot.** Em uma aplicação Rails, a classe do tipo costuma ser recarregada em desenvolvimento, e o
  registro, não. Use `config.to_prepare`, que roda no boot e depois de cada reload, para ter sempre a classe atual:

  ```ruby
  Rails.application.config.to_prepare do
    Params::Types.register(:hex_color, HexColorType.new)
  end
  ```

- O registro precisa acontecer antes da carga das classes que usam o tipo: um tipo desconhecido levanta `ArgumentError`.
- `:array` e `:hash` são estruturais. Não passam pelo registro, e não podem ser substituídos.
- **Dentro do módulo `Params::Types`**, `String`, `Integer`, `Date` e `DateTime` são os tipos da biblioteca. As classes
  do Ruby precisam do `::`, como em `::String`.
