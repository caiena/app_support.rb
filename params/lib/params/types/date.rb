# frozen_string_literal: true

module Params
  module Types
    # Data, só em ISO 8601 (AAAA-MM-DD)
    class Date < Base
      REGEX = /\A\d{4}-\d{2}-\d{2}\z/

      def cast(value)
        case value
        when ::DateTime then INVALID # um DateTime também é um Date, mas aceitá-lo descartaria o horário
        when ::Date then value
        when ::String then parse(value)
        else INVALID
        end
      end

      private

      def parse(text)
        matches?(text, REGEX) ? ::Date.iso8601(text) : INVALID
      rescue ::Date::Error # formato correto, mas a data não existe (ex: 2026-02-31)
        INVALID
      end
    end
  end
end
