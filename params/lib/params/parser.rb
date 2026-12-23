# frozen_string_literal: true

module Params
  # Executa um parse (uso interno): preenche os valores e os erros de uma instância de Params::Schema.
  #
  # As etapas são separadas para que as condições e regras enxerguem todos os parâmetros, qualquer que seja a ordem de
  # declaração, e para que um parâmetro que falhou em uma etapa não ganhe um segundo erro nas seguintes. Dentro de uma
  # etapa, todas as validações de um parâmetro rodam, como no Rails.
  class Parser
    NOT_SENT = Object.new.freeze

    def initialize(schema_class, raw, nested: false)
      @schema_class = schema_class
      @raw = raw
      @nested = nested
      # XXX: todo parâmetro enviado tem uma chave aqui. Os que falharam na estrutura ficam com `nil`.
      @values = {}
      @defaults = {}
      @schema = schema_class.send(:new, @values, @defaults)
    end

    def parse
      read_structure
      fill_defaults
      check_required
      run_param_validators
      run_rules
      @schema.run_callbacks(:validate)

      @schema
    end

    private

    def errors
      @schema.errors
    end

    # Em um schema aninhado, os parâmetros internos não existem: são assunto só de quem recebe a requisição
    def params
      @params ||= begin
        params = @schema_class.params_by_name.values
        @nested ? params.reject(&:internal?) : params
      end
    end


    # 1. Estrutura: presença da chave, null, tipo, aninhamento e `normalize:`

    def read_structure
      params.each do |param|
        value = raw_value(param)
        next if NOT_SENT.equal?(value)

        @values[param.name] = normalize(param, read_value(param, value))
      end
    end

    def raw_value(param)
      @raw.fetch(param.key) { @raw.fetch(param.name, NOT_SENT) }
    end

    def read_value(param, value)
      value = param.empty_value if empty_text?(value) && param.type != :object
      return read_empty(param) if value.nil?

      case param.type
      when :array then read_array(param, value)
      when :hash then read_hash(param, value, param.name)
      else read_scalar(param, value, param.name)
      end
    end

    # XXX: não use `==`, `blank?` ou `present?` em um valor: em uma associação do ActiveRecord, eles fazem uma consulta
    def empty_text?(value)
      value.is_a?(String) && value.empty?
    end

    def read_empty(param)
      add_error(param.name, :blank) unless param.null?
    end

    def read_array(param, value)
      return add_type_error(param, param.name, :array, value) unless value.is_a?(Array)

      value.each_with_index.map do |item, index|
        path = item_path(param, index)
        param.schema ? read_hash(param, item, path) : read_item(param, item, path)
      end
    end

    def read_item(param, item, path)
      return add_error(path, :blank) if item.nil? || (empty_text?(item) && !param.object?)

      read_scalar(param, item, path)
    end

    def read_hash(param, value, path)
      return add_type_error(param, path, :hash, value) unless value.is_a?(Hash)

      nested = Parser.new(param.schema, value, nested: true).parse
      nested.errors.each { |error| errors.import(error, attribute: "#{path}.#{error.attribute}") }
      nested.to_h
    end

    def read_scalar(param, value, path)
      result = param.scalar_type.cast(value)
      return result unless Types::INVALID.equal?(result)

      add_type_error(param, path, param.of || param.type, value)
    end

    def normalize(param, value)
      return value if param.normalize.nil? || value.nil? || @schema.failed?(param.name)

      normalized = param.normalize.call(value)
      normalized.nil? ? read_empty(param) : normalized
    end


    # 2. Padrões e obrigatoriedade dos que não vieram

    def fill_defaults
      params.each do |param|
        next if @schema.key?(param.name) || !param.default?

        default = param.default
        @defaults[param.name] = default.is_a?(Proc) ? run_lambda(default) : default.deep_dup
      end
    end

    def check_required
      params.each do |param|
        next if @schema.key?(param.name)

        add_error(param.name, :missing) if required?(param)
      end
    end

    def required?(param)
      param.required.is_a?(Hash) ? conditions_met?(param.required) : param.required
    end


    # 3. Validações de cada parâmetro e, nos arrays, de cada item

    def run_param_validators
      params.each do |param|
        value = @schema[param.name]
        next if value.nil?

        run_validators(param.validators) unless @schema.failed?(param.name)
        run_item_validators(param, value) if param.each_validators.any?
      end
    end

    def run_validators(validators)
      validators.each { |validator| validator.validate(@schema) if conditions_met?(validator.options) }
    end

    def run_item_validators(param, items)
      validators = param.each_validators.select { |validator| conditions_met?(validator.options) }

      items.each_with_index do |item, index|
        next if item.nil? # falhou na estrutura

        validators.each { |validator| run_item_validator(validator, item, item_path(param, index)) }
      end
    end

    def run_item_validator(validator, item, path)
      return if validator.options[:allow_blank] && item.blank?

      validator.validate_each(@schema, path, item)
    end


    # 4. Regras da classe. Rodam mesmo para parâmetros não enviados, menos para os que falharam nas etapas anteriores.

    def run_rules
      run_validators(@schema_class.rules.reject { |rule| rule.attributes.any? { |name| skip_rule_on?(name) } })
    end

    def skip_rule_on?(name)
      @schema.failed?(name) || (@nested && @schema_class.params_by_name[name.to_sym]&.internal?)
    end


    # Condições

    def conditions_met?(options)
      Array(options[:if]).all? { |condition| evaluate(condition) } &&
        Array(options[:unless]).none? { |condition| evaluate(condition) }
    end

    def evaluate(condition)
      condition.is_a?(Symbol) ? @schema.send(condition) : run_lambda(condition)
    end

    # Roda na instância do schema, que também pode ser recebida como argumento
    def run_lambda(lambda)
      lambda.arity.zero? ? @schema.instance_exec(&lambda) : @schema.instance_exec(@schema, &lambda)
    end


    # Erros. Os dois métodos retornam `nil`, que é o valor de um parâmetro que falhou.

    def add_error(path, code, **details)
      errors.add(path, code, **details)
      nil
    end

    # O valor enviado só acompanha o erro quando é simples: um Hash, um Array ou um arquivo não caberiam na resposta
    def add_type_error(param, path, expected_type, value)
      details = { type: expected_type }
      details[:value] = value if [String, Numeric, TrueClass, FalseClass].any? { |klass| value.is_a?(klass) }

      add_error(path, param.type_error, **details)
    end

    def item_path(param, index)
      :"#{param.name}[#{index}]"
    end
  end
end
