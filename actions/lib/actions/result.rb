# frozen_string_literal: true

module Actions
  # O resultado de uma action
  class Result
    # - errors: ActiveModel::Errors
    # - metadata: o Hash que a action preencheu
    attr_reader :errors, :metadata

    def initialize(value:, errors:, metadata:)
      @value = value
      @errors = errors
      @metadata = metadata
    end

    def ok?
      errors.empty?
    end

    def err?
      !ok?
    end

    # O retorno de `run`. Sempre `nil` em uma falha.
    def value
      @value if ok?
    end

    # Retorna um mapa de erros com o template:
    #   atributo => [{ error: :"#{código}", ...detalhes }, ...]
    def errors_as_json
      errors.group_by(&:attribute).transform_values { |errors| errors.map(&:details) }
    end
  end
end
