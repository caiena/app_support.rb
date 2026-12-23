# frozen_string_literal: true

require "active_support"
require "active_support/concern"
require "active_support/core_ext/hash/indifferent_access"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/object/deep_dup"
require "active_support/core_ext/string/inflections"
require "active_support/i18n"
require "active_model"

# Models sem persistência, sobre o ActiveModel (@see README.md)
module Models
end

# Todos os arquivos da gem. Um que usa outro na carga, como a classe pai, vem depois dele.
require_relative "models/enums"
require_relative "models/associations"
require_relative "models/model"
