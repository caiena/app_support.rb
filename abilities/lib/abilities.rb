# frozen_string_literal: true

require "active_support"
require "active_support/core_ext/class/attribute"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/inflections"
require "active_support/i18n"
require "cancancan"
require "zeitwerk"

# XXX: antes de `module Abilities`. É ao ver esse módulo ser criado que o Zeitwerk passa a carregar os arquivos de
# `abilities/`.
Zeitwerk::Loader.for_gem.setup

# Controle de acesso: papéis com regras, e a união deles (@see README.md)
#
# XXX: aqui só entram requires de outras bibliotecas. Os arquivos de `abilities/` são carregados pelo Zeitwerk, e não
# por um `require`.
module Abilities
end
