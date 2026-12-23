# frozen_string_literal: true

require "active_support"
require "active_support/concern"
require "active_support/core_ext/array/wrap"
require "active_support/core_ext/class/attribute"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/object/deep_dup"
require "active_support/core_ext/string/inflections"
require "active_model"
require "bigdecimal"
require "date"
require "zeitwerk"

# XXX: antes de `module Params`. É ao ver esse módulo ser criado que o Zeitwerk passa a carregar os arquivos de
# `params/`.
Zeitwerk::Loader.for_gem.setup

# Declaração, conversão e validação de parâmetros sobre o ActiveModel (@see README.md)
#
# XXX: aqui só entram requires de outras bibliotecas. Os arquivos de `params/` são carregados pelo Zeitwerk, e não por
# um `require`.
module Params
end
