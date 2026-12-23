# frozen_string_literal: true

module Params
  # Parâmetros inválidos. Carrega os erros do parse (ActiveModel::Errors).
  class InvalidError < StandardError
    # Uma requisição cujo corpo é um array chega em `params[:_json]`. O cliente não conhece esse nome, então ele sai do
    # caminho: `_json[0].code` vira `[0].code`, e `_json` vira "".
    ARRAY_BODY_PREFIX = /\A_json(?=\[|\z)/

    attr_reader :errors

    def initialize(errors)
      @errors = errors
      super("invalid params")
    end

    # Retorna um mapa de erros com o template:
    #   "#{caminho}" => [{ error: :"#{código}", ...detalhes }, ...]
    def errors_as_json
      errors
        .group_by { |error| error.attribute.to_s.sub(ARRAY_BODY_PREFIX, "") }
        .transform_values { |errors| errors.map(&:details) }
    end
  end
end
