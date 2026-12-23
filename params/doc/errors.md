# Erros

`parse` nunca levanta um erro de validação: ele fica em `errors`, que é um `ActiveModel::Errors`. Em um controller,
`parse_params!` levanta `Params::InvalidError`, e `errors_as_json` monta o corpo da resposta:

```ruby
class ItemParams < Params::Schema
  required :name, :string
  optional :quantity, :integer, greater_than: 0

  optional :rows, :array do
    optional :id, :integer
  end
end

parsed = ItemParams.parse(quantity: 0, rows: [{ id: 1 }, { id: "x" }])
error = Params::InvalidError.new(parsed.errors)

error.message        # => "invalid params"
error.errors_as_json # => { "rows[1].id" => [{ error: :invalid, type: :integer, value: "x" }], "name" => [{ error: :missing }], "quantity" => [{ error: :greater_than, value: 0, count: 0 }] }
```

É o mesmo formato dos erros de um model: um mapa de caminho para uma lista de `{ error: código, ...detalhes }`.

## Códigos

| Código | Quando |
|---|---|
| `missing` | a chave de um parâmetro obrigatório não foi enviada |
| `blank` | `null` ou `""` onde não é permitido, ou a validação `presence:` |
| `invalid` com `type` | o valor não é do tipo esperado, que vem em `type` |
| os do Rails | uma validação falhou: `greater_than`, `inclusion`, `too_long`, `invalid` (de `format:`, sem `type`)... |

A biblioteca só fornece códigos. As mensagens ficam com quem recebe a resposta.

**O valor enviado** acompanha o erro de tipo em `value`, quando é um texto, um número ou um booleano. Um hash, um array
ou um arquivo ficam de fora:

```ruby
ItemParams.parse(name: ["x"]).errors.details # => { name: [{ error: :invalid, type: :string }] }
ItemParams.parse(name: 1).errors.details     # => { name: [{ error: :invalid, type: :string, value: 1 }] }
```

## Caminhos

- `address.city`: um parâmetro dentro de um hash.
- `rows[0].id`: um parâmetro de uma linha.
- `rows[0]`: a própria linha não é um hash.
- `tags[2]`: um item de um array com `of:`.
- `rows`: o array em si, como em `length:` ou quando não é um array.

**Corpo que é um array:** o Rails o entrega em `params[:_json]`, um nome que o cliente não conhece. `errors_as_json` o
remove: `_json[0].code` vira `[0].code`, e `_json` vira `""`.

```ruby
schema = Class.new(Params::Schema) do
  required :_json, :array do
    required :code, :string
  end
end

Params::InvalidError.new(schema.parse(_json: [{}]).errors).errors_as_json # => { "[0].code" => [{ error: :missing }] }
```

## Outros códigos

**`type_error:`** troca o código do erro de tipo de um parâmetro e, em um array, o dos seus itens:

```ruby
schema = Class.new(Params::Schema) { optional :year, :integer, type_error: :invalid_type }
schema.parse(year: "abc").errors.details # => { year: [{ error: :invalid_type, type: :integer, value: "abc" }] }
```

**`message:` não muda o código.** É uma opção do Rails para o texto da mensagem, que não faz parte da resposta:

```ruby
schema = Class.new(Params::Schema) { optional :name, :string, presence: { message: :name_required } }
schema.parse(name: " ").errors.details # => { name: [{ error: :blank }] }
```

Para um código próprio, use `validate` com `errors.add`, ou um validator.
