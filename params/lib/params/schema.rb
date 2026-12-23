# frozen_string_literal: true

module Params
  # Base das classes de parâmetros: declare com a DSL e leia com `parse` (@see doc/dsl.md)
  #
  #   class PersonParams < Params::Schema
  #     required :name, :string, presence: true
  #   end
  #
  #   parsed = PersonParams.parse(name: "Ana")
  #   parsed.valid? # => true
  #   parsed.to_h   # => { name: "Ana" }
  #
  # XXX: não crie outros métodos de instância aqui, nem privados. Um parâmetro com o mesmo nome ficaria sem leitor, sem
  # nenhum aviso. O que for interno vai em Params::Parser.
  class Schema
    include ActiveModel::Validations

    NUMERICALITY_SHORT_FORMS = %i[greater_than less_than greater_than_or_equal_to less_than_or_equal_to].freeze

    # Aceitas pelo Rails, mas aqui seriam ignoradas em silêncio: não há contexto de validação, e os erros são sempre
    # coletados.
    UNSUPPORTED_OPTIONS = %i[on except_on strict].freeze

    class << self
      # Retorna uma instância já validada. `raw` é um Hash com chaves string ou symbol; `nil` equivale a {}.
      def parse(raw)
        raise ArgumentError, "expected a Hash or nil, got #{raw.class}" unless raw.nil? || raw.is_a?(Hash)

        Parser.new(self, raw || {}).parse
      end

      # XXX: privado porque `new(raw)` criaria uma instância que nunca foi validada, e que responderia `valid?` com true
      private :new

      def param(name, type, **options, &block)
        name = name.to_sym
        own_params[name] = Param.new(
          name, type, options.slice(*Param::OPTIONS),
          validators: build_validators(name, options.except(*Param::OPTIONS)),
          each_validators: build_validators(name, options[:each] || {}),
          &block
        )

        Param.define_reader(self, name) unless @replaying
        clear_cache
      end

      def required(name, type, **options, &block)
        reject_required_option!(name, options)
        param(name, type, **options, required: true, &block)
      end

      def optional(name, type, **options, &block)
        reject_required_option!(name, options)
        param(name, type, **options, required: false, &block)
      end

      # Monta uma nova classe: a classe pai (`extends` ou esta), depois cada concern na ordem da lista, depois o bloco
      def compose(extends: nil, includes: [], &block)
        concerns = Array.wrap(includes)
        check_parent!(extends) if extends
        check_concerns!(concerns)

        Class.new(extends || self) do
          concerns.each { |concern| include concern }
          class_eval(&block) if block
        end
      end

      # (uso interno) Repete as chamadas à DSL gravadas por um Params::Concern, que já criou os leitores no módulo dele
      def replay(calls)
        @replaying = true
        calls.each { |macro, args, options, block| public_send(macro, *args, **options, &block) }
      ensure
        @replaying = false
      end

      # Nomes dos parâmetros, inclusive os herdados
      def param_names
        params_by_name.keys
      end

      # (uso interno) Definições por nome, inclusive as herdadas. O `merge` mantém a posição original de um parâmetro
      # redefinido.
      def params_by_name
        @params_by_name ||= (self == Schema ? {} : superclass.params_by_name).merge(own_params)
      end

      # (uso interno) Há algum parâmetro `:object`, em qualquer nível? `visited` evita um ciclo entre schemas.
      def objects?(visited = [])
        return false if visited.include?(self)

        visited << self
        params_by_name.each_value.any? { |param| param.object? || param.schema&.objects?(visited) }
      end

      # (uso interno) Validators das regras da classe (`validates` fora de um `param`), inclusive os herdados
      def rules
        @rules ||= (self == Schema ? [] : superclass.rules) + own_rules
      end

      # O `validates` do ActiveModel cria cada validator e o entrega aqui. Guardamos os EachValidators para rodá-los na
      # etapa certa do parse; métodos, blocos e os demais validators seguem como callbacks.
      def validate(*args, &block)
        check_validation_options!(args.last) if args.last.is_a?(Hash)

        validator = args.first
        return super unless validator.is_a?(ActiveModel::EachValidator)
        return @captured_validators << validator if @captured_validators

        own_rules << validator
        clear_cache
      end

      # Separa uma regra sobre vários atributos em uma por atributo. Assim, em `validates :a, :b, presence: true`, uma
      # falha anterior em `a` não impede a validação de `b`.
      def validates_with(*args, &block)
        reject_confirmation!(args)

        options = args.extract_options!
        attributes = Array(options[:attributes])
        return super(*args, options, &block) unless attributes.size > 1 && args.all? { |arg| each_validator?(arg) }

        attributes.each { |attribute| super(*args, options.merge(attributes: [attribute]), &block) }
      end

      # O ActiveModel usa o nome da classe nas mensagens de erro, e uma classe anônima não tem um
      def model_name
        return super unless anonymous?

        @model_name ||= ActiveModel::Name.new(self, nil, "Params")
      end

      private

      def own_params
        @own_params ||= {}
      end

      def own_rules
        @own_rules ||= []
      end

      def clear_cache
        @params_by_name = nil
        @rules = nil
      end

      def build_validators(name, options)
        if options.key?(:in) && options.key?(:inclusion)
          raise ArgumentError, "param #{name.inspect}: use either in: or inclusion:, not both"
        end

        options = expand_short_forms(options)
        return [] if options.empty?

        @captured_validators = []
        validates name, **options
        @captured_validators
      ensure
        @captured_validators = nil
      end

      # greater_than: 0 => numericality: { greater_than: 0 } e in: [...] => inclusion: { in: [...] }
      def expand_short_forms(options)
        expanded = options.except(:in, *NUMERICALITY_SHORT_FORMS)
        limits = options.slice(*NUMERICALITY_SHORT_FORMS)

        if limits.any?
          numericality = expanded[:numericality]
          expanded[:numericality] = numericality.is_a?(Hash) ? numericality.merge(limits) : limits
        end

        expanded[:inclusion] = { in: options[:in] } if options.key?(:in)
        expanded
      end

      def each_validator?(validator_class)
        validator_class <= ActiveModel::EachValidator
      end

      def check_parent!(parent)
        return if parent.is_a?(Class) && parent < Schema

        raise ArgumentError, "extends: must be a Params::Schema subclass, got #{parent.inspect}"
      end

      def check_concerns!(concerns)
        invalid = concerns.reject { |concern| concern.is_a?(Concern) }
        raise ArgumentError, "includes: only accepts Params::Concern modules, got #{invalid.inspect}" if invalid.any?
      end

      def reject_required_option!(name, options)
        return unless options.key?(:required)

        raise ArgumentError, "param #{name.inspect}: use `param` to pass required:"
      end

      def check_validation_options!(options)
        unsupported = options.keys & UNSUPPORTED_OPTIONS
        raise ArgumentError, "unsupported options: #{unsupported.map(&:inspect).join(", ")}" if unsupported.any?

        options.slice(:if, :unless).each do |key, value|
          next if Param.valid_condition?(value)

          raise ArgumentError, "#{key}: must be a symbol, a lambda or a list of them, got #{value.inspect}"
        end
      end

      # XXX: o validator do Rails criaria na classe um atributo `<nome>_confirmation`, que nada preenche. Ele seria
      # sempre `nil`, e a confirmação passaria em silêncio.
      def reject_confirmation!(validators)
        confirmation = ActiveModel::Validations::ConfirmationValidator
        return if validators.none? { |validator| validator.is_a?(Class) && validator <= confirmation }

        raise ArgumentError, "confirmation: isn't supported: declare both params and compare them with `validate`"
      end
    end

    # Os Hashes que o Params::Parser preenche durante o parse: os valores enviados e os de `default:`
    def initialize(values, defaults)
      @values = values
      @defaults = defaults
    end

    # XXX: só responde. O `valid?` do Rails limparia os erros do parse e validaria de novo. O `validate` do Rails é um
    # alias dele, por isso os dois são redefinidos.
    def valid?(_context = nil)
      errors.empty?
    end

    def validate(_context = nil)
      valid?
    end

    # Parâmetros enviados ou com `default:`, com chaves symbol. O conteúdo só é garantido quando `valid?`.
    def to_h
      @values.merge(@defaults).reject { |name, _value| self.class.params_by_name[name].internal? }
    end

    def [](name)
      @values.fetch(name.to_sym) { @defaults[name.to_sym] }
    end

    # O parâmetro foi enviado, mesmo que como `null`? Um `default:` não conta.
    def key?(name)
      @values.key?(name.to_sym)
    end

    # O parâmetro, ou algo dentro dele, tem algum erro?
    def failed?(name)
      return false if errors.empty?

      nested_prefixes = ["#{name}.", "#{name}["]
      errors.any? { |error| error.attribute == name.to_sym || error.attribute.start_with?(*nested_prefixes) }
    end

    # Os caminhos de erro (ex: `roles[1]`) também chegam aqui, e não são parâmetros: retorna `nil`
    def read_attribute_for_validation(name)
      self[name]
    end
  end
end
