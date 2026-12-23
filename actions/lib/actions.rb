# frozen_string_literal: true

require "active_support"
require "active_support/concern"
require "active_support/core_ext/hash/keys"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/string/inflections"
require "active_model"
require "params"

# Operações de negócio, com parâmetros declarados e validados (@see README.md)
module Actions
end

# Todos os arquivos da gem. Um que usa outro na carga, como a classe pai, vem depois dele.
require_relative "actions/error"
require_relative "actions/invalid_error"
require_relative "actions/run_error"
require_relative "actions/result"
require_relative "actions/action"
require_relative "actions/actor"
