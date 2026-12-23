# frozen_string_literal: true

module Params
  module Types
    # Inteiro, ou texto que o próprio Ruby aceita como inteiro na base 10. Floats são inválidos, inclusive 1.0.
    class Integer < Base
      def cast(value)
        case value
        when ::Integer then value
        when ::String then Integer(value, 10, exception: false) || INVALID
        else INVALID
        end
      end
    end
  end
end
