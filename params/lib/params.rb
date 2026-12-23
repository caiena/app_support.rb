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

# Declaração, conversão e validação de parâmetros sobre o ActiveModel (@see README.md)
module Params
end

# Todos os arquivos da gem. Um que usa outro na carga, como a classe pai, vem depois dele.
require_relative "params/types"
require_relative "params/types/base"
require_relative "params/types/boolean"
require_relative "params/types/date"
require_relative "params/types/date_time"
require_relative "params/types/decimal"
require_relative "params/types/instance"
require_relative "params/types/integer"
require_relative "params/types/string"
require_relative "params/param"
require_relative "params/concern"
require_relative "params/parser"
require_relative "params/schema"
require_relative "params/invalid_error"
require_relative "params/controller"
