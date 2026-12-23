# frozen_string_literal: true

module Actions
  # Base dos erros levantados por `call!`. O Result da falha está em `result`.
  class Error < StandardError
    attr_reader :result

    # XXX: a mensagem vai para logs e para o monitoramento de erros. Por isso só tem os atributos e os códigos, nunca um
    # valor, que pode ser uma senha. Um erro com um texto no lugar do código também poderia conter um valor.
    def initialize(action_class, result)
      @result = result
      codes = result.errors.map { |error| "#{error.attribute} #{error.type.is_a?(Symbol) ? error.type : "(text)"}" }

      super("#{action_class}: #{codes.join(", ")}")
    end
  end
end
