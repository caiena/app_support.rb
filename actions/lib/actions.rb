# frozen_string_literal: true

require "active_support"
require "active_support/concern"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/inflections"
require "active_model"
require "zeitwerk"
require "params"

# XXX: antes de `module Actions`. É ao ver esse módulo ser criado que o Zeitwerk passa a carregar os arquivos de
# `actions/`.
Zeitwerk::Loader.for_gem.setup

# Operações de negócio, com parâmetros declarados e validados (@see README.md)
#
# XXX: aqui só entram requires de outras bibliotecas. Os arquivos de `actions/` são carregados pelo Zeitwerk, e não por
# um `require`.
module Actions
end
