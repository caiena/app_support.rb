# frozen_string_literal: true

module Params
  module Types
    # Número decimal finito, sempre retornado como BigDecimal
    class Decimal < Base
      REGEX = /\A\s*[+-]?\d+(\.\d+)?\s*\z/

      def cast(value)
        return INVALID unless acceptable?(value)

        # XXX: passa por `to_s` porque BigDecimal(0.1) exige uma precisão, e "0.1" é o número que foi enviado.
        BigDecimal(value.to_s)
      end

      private

      def acceptable?(value)
        case value
        when ::Integer, ::Float, ::BigDecimal then value.finite?
        when ::String then matches?(value, REGEX)
        else false
        end
      end
    end
  end
end
