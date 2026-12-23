# frozen_string_literal: true

module Params
  module Types
    # Data e hora, só em ISO 8601, com segundos e fuso. Sempre retornada como DateTime.
    class DateTime < Base
      # XXX: o fuso é conferido aqui porque o Ruby não o faz: `DateTime.iso8601` lê "+99:99" como UTC, sem avisar
      OFFSET_REGEX = /Z|[+-](?:[01]\d|2[0-3]):?[0-5]\d/
      REGEX = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:#{OFFSET_REGEX})\z/

      def cast(value)
        return value if value.is_a?(::DateTime)
        # XXX: `is_a?` no lugar de `case/when` porque só ele reconhece um ActiveSupport::TimeWithZone como Time
        return value.to_datetime if value.is_a?(::Time)

        value.is_a?(::String) ? parse(value) : INVALID
      end

      private

      def parse(text)
        matches?(text, REGEX) ? ::DateTime.iso8601(text) : INVALID
      rescue ArgumentError # data ou hora inexistente, ou texto acima do limite de tamanho do Ruby
        INVALID
      end
    end
  end
end
