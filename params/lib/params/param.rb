# frozen_string_literal: true

module Params
  # Definição de um parâmetro (uso interno). Confere as opções da DSL na carga da classe, para que um erro de
  # declaração apareça no boot, e não na primeira requisição.
  class Param
    # Opções da própria biblioteca. As demais são validações, e vão para o `validates` do ActiveModel.
    OPTIONS = %i[required null allow_nil default normalize of each schema class_name type_error internal].freeze

    STRUCTURAL_TYPES = %i[array hash].freeze

    # Cria o leitor de um parâmetro em `owner`, que é um Params::Schema ou o módulo de um Params::Concern. Um parâmetro
    # com o nome de um método existente (ex: `format`) fica sem leitor: use `self[:format]`.
    def self.define_reader(owner, name)
      return if Schema.method_defined?(name) || Schema.private_method_defined?(name)

      owner.define_method(name) { self[name] }
    end

    # Condição de `if:` ou `unless:`: um symbol, uma lambda ou uma lista deles
    def self.valid_condition?(value)
      conditions = value.is_a?(Array) ? value : [value]

      conditions.any? && conditions.all? { |condition| condition.is_a?(Symbol) || condition.is_a?(Proc) }
    end

    # - required: true, false ou as condições, como { if:, unless: }
    # - of: nome do tipo dos itens de um array de escalares
    # - scalar_type: o tipo (objeto com `cast`) do valor ou, em um array de escalares, dos itens
    # - schema: o Params::Schema do hash ou de cada linha do array
    # - default: um valor ou uma lambda. Só existe quando `default?`
    # - normalize: objeto com `call`, ou nil
    attr_reader :name, :key, :type, :required, :of, :scalar_type, :schema, :default, :normalize, :type_error,
      :validators, :each_validators

    def initialize(name, type, options, validators:, each_validators:, &block)
      @name = name
      @key = name.to_s
      @type = type
      @of = options[:of]
      @options = options
      @validators = validators
      @each_validators = each_validators

      check_null!
      check_default!
      check_normalize!
      check_structure!(block)
      check_class_name!

      @required = normalize_required(options.fetch(:required, false))
      @type_error = options.fetch(:type_error, :invalid)
      @default = options[:default]
      @normalize = options[:normalize]
      @schema = block ? Class.new(Schema, &block) : options[:schema]
      @scalar_type = build_scalar_type unless @schema
    end

    def null?
      @options[:null] || @options[:allow_nil] || false
    end

    def internal?
      @options[:internal] || false
    end

    def default?
      @options.key?(:default)
    end

    # O valor, ou cada item do array, é um objeto?
    def object?
      (of || type) == :object
    end

    # O que "" significa. Em um array ou hash não anulável, é uma coleção vazia: um formulário envia assim "nenhum item"
    def empty_value
      return if null?

      case type
      when :array then []
      when :hash then {}
      end
    end

    private

    def check_null!
      fail_with! "use either null: or allow_nil:, not both" if @options.key?(:null) && @options.key?(:allow_nil)
    end

    def check_default!
      return if !default? || @options.fetch(:required, false) == false

      fail_with! "default: is only for an optional param, since it's used when the param wasn't sent"
    end

    def check_normalize!
      return if !@options.key?(:normalize) || @options[:normalize].respond_to?(:call)

      fail_with! "normalize: must respond to call"
    end

    def check_class_name!
      return unless @options.key?(:class_name)

      fail_with! "class_name: is only for :object" unless object?
      fail_with! "class_name: must be a String" unless @options[:class_name].is_a?(String)
    end

    def check_structure!(block)
      case type
      when :array then check_array!(block)
      when :hash then check_hash!(block)
      else check_scalar!(block)
      end

      check_schema! if @options[:schema]
    end

    def check_array!(block)
      sources = [block, @options[:schema], @options[:of]].compact

      fail_with! "an :array needs exactly one of: a block, schema: or of:" unless sources.one?
      fail_with! "each: needs of:" if @options[:each] && !@options[:of]
      fail_with! "of: must be a scalar type" if STRUCTURAL_TYPES.include?(@options[:of])
    end

    def check_hash!(block)
      sources = [block, @options[:schema]].compact

      fail_with! "a :hash needs either a block or schema:" unless sources.one?
      reject_options! :of, :each
    end

    def check_scalar!(block)
      Types.fetch(type)

      fail_with! "a block is only for :array and :hash" if block
      reject_options! :of, :each, :schema
    end

    def check_schema!
      schema = @options[:schema]
      fail_with! "schema: must be a Params::Schema subclass" unless schema.is_a?(Class) && schema < Schema
    end

    def reject_options!(*names)
      names.each { |name| fail_with! "#{name}: can't be used with #{type.inspect}" if @options[name] }
    end

    def build_scalar_type
      @options[:class_name] ? Types::Instance.new(@options[:class_name]) : Types.fetch(of || type)
    end

    def normalize_required(required)
      case required
      when true, false then required
      when Proc then { if: required }
      when Hash
        check_conditions!(required)
        required
      else fail_with! "required: must be true, false, a lambda or { if:, unless: }"
      end
    end

    def check_conditions!(conditions)
      if conditions.empty? || (conditions.keys - %i[if unless]).any?
        fail_with! "required: only accepts the keys if: and unless:"
      end

      conditions.each do |key, value|
        fail_with! "required: #{key}: must be a symbol, a lambda or a list of them" unless Param.valid_condition?(value)
      end
    end

    def fail_with!(message)
      raise ArgumentError, "param #{name.inspect}: #{message}"
    end
  end
end
