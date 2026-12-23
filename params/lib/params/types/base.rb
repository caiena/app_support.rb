# frozen_string_literal: true

module Params
  module Types
    # Base dos tipos escalares. São estritos de propósito: os do Rails transformam "abc" em 0 e "banana" em true.
    #
    # XXX: dentro de Params::Types, `String`, `Integer`, `Date` e `DateTime` são os tipos da biblioteca. Para as
    # classes do Ruby, escreva sempre com `::` (`::String`, `::Integer`...). Os métodos de conversão `Integer(...)` e
    # `BigDecimal(...)` não são afetados.
    class Base
      # Retorna o valor convertido ou Params::Types::INVALID. Nunca recebe `nil` nem "": o parser trata os vazios antes.
      def cast(_value)
        raise NotImplementedError, "#{self.class} must implement #cast"
      end

      private

      # XXX: uma regex aplicada a um texto com bytes inválidos levanta ArgumentError. Aqui ele só não corresponde.
      def matches?(text, regex)
        text.valid_encoding? && text.match?(regex)
      end
    end
  end
end
