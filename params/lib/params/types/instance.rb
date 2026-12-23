# frozen_string_literal: true

module Params
  module Types
    # Um objeto Ruby, como um model. É o tipo `:object` da DSL, mas aqui não se chama `Object`, que dentro de
    # Params::Types esconderia a classe do Ruby.
    class Instance < Base
      # `class_name` é um texto, resolvido a cada uso: as classes de uma aplicação Rails são recarregadas
      def initialize(class_name = nil)
        super()
        @class_name = class_name
      end

      def cast(value)
        @class_name.nil? || value.is_a?(@class_name.constantize) ? value : INVALID
      end
    end
  end
end
