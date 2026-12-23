# Changelog

## 0.2.0

Sem a dependência do CanCanCan: as regras agora são desta biblioteca, com os mesmos nomes e a mesma precedência.

- **`Abilities::AccessDenied` é uma classe própria.** Um `rescue CanCan::AccessDenied` não a captura mais.
- **Os outros argumentos de `can?` vão direto para o bloco.** Antes, o primeiro era um atributo, e um `nil` no lugar dele
  era descartado: `can?(:read, book, nil, reader)` agora é `can?(:read, book, reader)`.
- **Uma regra só para uma subclasse não vale para a classe pai**, nem com STI.
- **A mensagem padrão é só a de `unauthorized.default`**, no I18n. As chaves por ação e recurso não são mais lidas.
- **Não existem mais** `accessible_by`, os métodos para controllers, as regras por atributo, `alias_action`, `merge` e
  condições com um Hash dentro de outro. O matcher `be_able_to`, do RSpec, também era do CanCanCan.

A gem também não depende mais do Zeitwerk: todos os arquivos são carregados no boot.

## 0.1.0

Primeira versão. Os papéis, a ability que os une e as audiências, sobre o CanCanCan.
