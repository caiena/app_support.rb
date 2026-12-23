# frozen_string_literal: true

module Params
  module Types
    # Texto, sem nenhuma alteração (nem `strip`)
    class String < Base
      def cast(value)
        value.is_a?(::String) ? value : INVALID
      end
    end
  end
end
