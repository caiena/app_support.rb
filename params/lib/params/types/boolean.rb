# frozen_string_literal: true

module Params
  module Types
    # Booleano, ou uma das representações abaixo. Qualquer outro valor é inválido.
    class Boolean < Base
      TRUE_VALUES = [
        true, 1, "1", "on", "On", "ON", "t", "true", "True", "TRUE", "T", "y", "yes", "Yes", "YES", "Y"
      ].freeze
      FALSE_VALUES = [
        false, 0, "0", "off", "Off", "OFF", "f", "false", "False", "FALSE", "F", "n", "no", "No", "NO", "N"
      ].freeze

      # XXX: um Hash compara as chaves com `eql?`, então 1.0 não é aceito no lugar de 1.
      VALUES = {
        **TRUE_VALUES.to_h { |value| [value, true] },
        **FALSE_VALUES.to_h { |value| [value, false] },
      }.freeze

      def cast(value)
        VALUES.fetch(value, INVALID)
      end
    end
  end
end
