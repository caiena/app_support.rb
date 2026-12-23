# frozen_string_literal: true

module Params
  # Torna um módulo de parâmetros reutilizável, por `includes:` ou por um `include` comum:
  #
  #   module Paginated
  #     extend Params::Concern
  #
  #     optional :page, :integer, greater_than: 0
  #   end
  #
  # É um ActiveSupport::Concern que também grava as chamadas à DSL feitas direto no módulo, e as repete em cada
  # Params::Schema que o inclui. Outras macros de classe (ex: `validates_with`) não são gravadas: use `included do`.
  module Concern
    include ActiveSupport::Concern

    PARAM_MACROS = %i[param required optional].freeze
    RULE_MACROS = %i[validates validate].freeze

    # XXX: `extended` não é herdado pelo `include` acima, e é nele que o Rails prepara o módulo
    def self.extended(base)
      super
      ActiveSupport::Concern.extended(base)
    end

    # XXX: o leitor é criado aqui no módulo, e não na classe que o inclui, onde ficaria na frente de todos os concerns.
    # Assim vale a ordem de métodos do Ruby: este módulo, os seguintes e o bloco podem redefini-lo, com `super`.
    PARAM_MACROS.each do |macro|
      define_method(macro) do |name, *args, **options, &block|
        Param.define_reader(self, name)
        recorded_calls << [macro, [name, *args], options, block]
      end
    end

    RULE_MACROS.each do |macro|
      define_method(macro) do |*args, **options, &block|
        recorded_calls << [macro, args, options, block]
      end
    end

    # XXX: a decisão de repetir é tomada antes do `super`. O retorno dele não serve para isso, porque é o do bloco
    # `included do`, que pode ser `false`.
    def append_features(base)
      check_target!(base)
      first_inclusion = base.is_a?(Class) && !base.include?(self)

      super
      base.replay(recorded_calls) if first_inclusion
    end

    def prepend_features(_base)
      raise ArgumentError, "#{inspect} can't be prepended: use include"
    end

    private

    def recorded_calls
      @recorded_calls ||= []
    end

    # Fora de um schema, os parâmetros seriam perdidos em silêncio. Em outro concern, o ActiveSupport::Concern adia a
    # inclusão até a classe final.
    def check_target!(base)
      return if base.is_a?(Class) ? base <= Schema : base.is_a?(ActiveSupport::Concern)

      raise ArgumentError, "#{inspect} can only be included in a Params::Schema or in another concern, not in #{base}"
    end
  end
end
