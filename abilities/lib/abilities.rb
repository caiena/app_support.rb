# frozen_string_literal: true

require "active_support"
require "active_support/core_ext/class/attribute"
require "active_support/core_ext/object/blank"
require "active_support/i18n"

# Controle de acesso: papéis com regras, e a união deles (@see README.md)
module Abilities
end

# Todos os arquivos da gem. Um que usa outro na carga, como a classe pai, vem depois dele.
require_relative "abilities/access_denied"
require_relative "abilities/rule"
require_relative "abilities/role"
require_relative "abilities/ability"
