# frozen_string_literal: true

require "active_support"
require "active_support/concern"
require "active_support/core_ext/hash/indifferent_access"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/object/deep_dup"
require "active_support/core_ext/string/inflections"
require "active_support/i18n"
require "active_model"
require "zeitwerk"

# XXX: antes de `module Models`. É ao ver esse módulo ser criado que o Zeitwerk passa a carregar os arquivos de
# `models/`.
Zeitwerk::Loader.for_gem.setup

# Models sem persistência, sobre o ActiveModel (@see README.md)
#
# XXX: aqui só entram requires de outras bibliotecas. Os arquivos de `models/` são carregados pelo Zeitwerk, e não por
# um `require`.
module Models
end
