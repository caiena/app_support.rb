# frozen_string_literal: true

module Abilities
  # O erro de `authorize!`, com `action`, `subject`, `conditions` e `message`.
  #
  # XXX: é a mesma classe, e não uma subclasse. Quem levanta o erro é o CanCanCan, e um `rescue` com qualquer um dos
  # dois nomes precisa capturá-lo.
  AccessDenied = CanCan::AccessDenied
end
