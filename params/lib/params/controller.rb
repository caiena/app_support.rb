# frozen_string_literal: true

module Params
  # Declaração e leitura dos parâmetros de cada action de um controller:
  #
  #   params_for :show do
  #     required :id, :integer, greater_than: 0
  #   end
  #
  #   def show
  #     data = parse_params!
  #   end
  #
  # Só depende de `params` (com `to_unsafe_h`) e de `action_name`.
  module Controller
    extend ActiveSupport::Concern

    included do
      # classe pai dos schemas declarados sem `extends:`
      class_attribute :params_base_class, instance_accessor: false, default: ::Params::Schema
    end

    class_methods do
      # Com bloco, `extends:` ou `includes:`, declara o schema da action. Sem nenhum deles, consulta.
      #
      # XXX: os schemas são de cada controller. Uma subclasse não herda os do pai.
      def params_for(action, extends: nil, includes: [], &block)
        @params_schemas ||= {}

        if block || extends || Array.wrap(includes).any?
          schema = params_base_class.compose(extends: extends, includes: includes, &block)
          raise ArgumentError, "params_for #{action.inspect}: a request can't carry an :object param" if schema.objects?

          @params_schemas[action.to_sym] = schema
        end

        @params_schemas[action.to_sym]
      end
    end

    # Retorna um Hash com os parâmetros declarados que foram enviados, ou levanta Params::InvalidError
    def parse_params!(action = action_name)
      schema = self.class.params_for(action)
      raise ArgumentError, "params not defined for action #{action.inspect}" unless schema

      # XXX: `to_unsafe_h` não altera `params`, e o schema já é a lista do que pode ser lido
      parsed = schema.parse(params.to_unsafe_h)
      raise InvalidError, parsed.errors if parsed.invalid?

      parsed.to_h
    end
  end
end
