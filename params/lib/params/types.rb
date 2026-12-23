# frozen_string_literal: true

module Params
  # Registro dos tipos escalares, pelo nome usado na DSL. `:array` e `:hash` são estruturais e não passam por aqui:
  # quem os trata é o Params::Parser.
  module Types
    # Resposta de `cast` para um valor que o tipo não aceita. Não usamos `nil` porque ele não diria se o valor é
    # inválido ou vazio. Compare sempre com `equal?`.
    INVALID = Object.new.freeze

    class << self
      def fetch(name)
        registry.fetch(name) do
          raise ArgumentError, "unknown type #{name.inspect}. Known types: #{registry.keys.map(&:inspect).join(", ")}"
        end
      end

      # `type` é qualquer objeto com `cast(value)`, normalmente uma instância de subclasse de Params::Types::Base
      def register(name, type)
        registry[name] = type
      end

      private

      # XXX: montado no primeiro uso, e não na carga do módulo, para que cada tipo seja carregado pelo Zeitwerk
      # quando este arquivo já terminou de definir o que eles usam.
      def registry
        @registry ||= {
          string: Types::String.new,
          integer: Types::Integer.new,
          decimal: Types::Decimal.new,
          boolean: Types::Boolean.new,
          date: Types::Date.new,
          datetime: Types::DateTime.new,
          object: Types::Instance.new,
        }
      end
    end
  end
end
