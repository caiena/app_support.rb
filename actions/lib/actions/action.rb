# frozen_string_literal: true

module Actions
  # Base das actions: declare os parâmetros com `params` e implemente `run` (@see README.md)
  #
  #   class CloseEventAction < Actions::Action
  #     params do
  #       required :event, :object, class_name: "Event"
  #       optional :reason, :string, null: true
  #     end
  #
  #     def run
  #       event.update(state: "closed", reason: reason)
  #       errors.merge! event.errors
  #       event
  #     end
  #   end
  #
  #   result = CloseEventAction.call(event: event)
  #   result.ok? # => true
  #
  # XXX: um parâmetro não pode ter o nome de um método de instância daqui, nem privado. Pense nisso antes de criar um.
  class Action
    include ActiveModel::Validations

    class << self
      # Declara parâmetros, com as opções de Params::Schema.compose. Soma aos que a action já tem, próprios ou herdados.
      def params(extends: nil, includes: [], &block)
        raise ArgumentError, "params needs a block, extends: or includes:" unless block || extends || includes.present?

        # `extends:` troca a classe pai do schema: o que já foi declarado seria perdido em silêncio
        if extends && params_schema != Params::Schema
          raise ArgumentError, "#{self} already has params: extends: can only be used in the first declaration"
        end

        schema = params_schema.compose(extends: extends, includes: includes, &block)
        define_readers(schema.param_names - params_schema.param_names)
        @params_schema = schema
      end

      # O Params::Schema com todos os parâmetros. Sem nenhuma declaração, um schema vazio.
      def params_schema
        @params_schema || (self == Action ? Params::Schema : superclass.params_schema)
      end

      def call(...)
        new(...).call
      end

      def call!(...)
        new(...).call!
      end

      private

      # Em um módulo, para que a classe possa redefinir um leitor e chamar `super`.
      #
      # XXX: só para nomes novos. Um parâmetro redeclarado já tem um leitor, e outro ficaria na frente do que a classe
      # pai redefiniu.
      def define_readers(names)
        reserved = names.select { |name| reserved_name?(name) }
        raise ArgumentError, "params with the name of a method of #{superclass}: #{reserved.inspect}" if reserved.any?

        include(Module.new { names.each { |name| define_method(name) { @params[name] } } })
      end

      # Os métodos privados que todo objeto tem, como `format` e `test`, podem ser cobertos por um leitor
      def reserved_name?(name)
        return true if superclass.method_defined?(name)

        superclass.private_method_defined?(name) && ![Kernel, Object].include?(superclass.instance_method(name).owner)
      end
    end

    # Um Hash com chaves string ou symbol, ou argumentos nomeados. Chaves desconhecidas são ignoradas.
    def initialize(raw = {})
      @params = self.class.params_schema.parse(raw)
    end

    # Implemente na subclasse. Sinalize uma falha com `errors`; o retorno é o `value` do Result.
    def run
      raise NotImplementedError, "#{self.class} must implement #run"
    end

    # Valida e executa. Sempre retorna um Result.
    #
    # XXX: não implemente com um `rescue` de `call!`. Ele também capturaria o erro do `call!` de outra action, chamada
    # dentro de `run`.
    def call
      valid? ? build_result(run) : build_result
    end

    # Como `call`, mas uma falha levanta InvalidError (na validação) ou RunError (em `run`)
    def call!
      raise InvalidError.new(self.class, build_result) unless valid?

      result = build_result(run)
      raise RunError.new(self.class, result) if result.err?

      result
    end

    # Informações extras para quem chamou, como um total. Vai para o Result.
    def metadata
      @metadata ||= {}
    end

    # O parâmetro foi enviado, mesmo que como `nil`? Um `default:` não conta.
    def key?(name)
      @params.key?(name)
    end

    # Os parâmetros enviados ou com `default:`, com chaves symbol. São os valores do schema: um leitor redefinido na
    # action não é usado. O conteúdo só é garantido quando `valid?`.
    def to_h
      @params.to_h
    end

    # O parâmetro, ou algo dentro dele, tem algum erro?
    def failed?(name)
      nested_prefixes = ["#{name}.", "#{name}["]
      errors.any? { |error| error.attribute == name.to_sym || error.attribute.start_with?(*nested_prefixes) }
    end

    # O mesmo mapa do Result, para quem só valida, sem executar
    def errors_as_json
      build_result.errors_as_json
    end

    # Os caminhos de erro (ex: `[0].book_id`) também chegam aqui, e não são métodos: retorna `nil`.
    #
    # XXX: os métodos daqui ficam de fora. A mensagem de um erro em `:run` executaria a action.
    def read_attribute_for_validation(name)
      public_send(name) if respond_to?(name) && !Action.method_defined?(name)
    end

    private

    # Chamado pelo `valid?` do ActiveModel, depois de limpar `errors`
    #
    # XXX: não use `errors.import`. A mensagem de um erro importado é a do schema, e não a que a action definiu no i18n.
    def run_validations!
      @params.errors.each { |error| errors.add(error.attribute, error.raw_type, **error.options) }
      super
    end

    def build_result(value = nil)
      Result.new(value: value, errors: errors, metadata: metadata)
    end
  end
end
