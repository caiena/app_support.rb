# frozen_string_literal: true

module Abilities
  # Uma regra de um papel (uso interno): concede (`can`) ou nega (`cannot`) ações em recursos
  class Rule
    # Uma ação também concede, ou nega, as que estão na sua lista
    INCLUDED_ACTIONS = { read: %i[index show], create: %i[new], update: %i[edit] }.freeze

    # - grant: `true` em `can`, `false` em `cannot`
    # - conditions: um Hash de atributos e valores esperados
    # - block: recebe o recurso e os outros argumentos da consulta
    def initialize(grant, actions, subjects, conditions, block)
      @grant = grant
      @actions = Array(actions).map(&:to_sym).flat_map { |action| [action, *INCLUDED_ACTIONS[action]] }
      @subjects = subjects.respond_to?(:to_ary) ? subjects.to_ary : [subjects]
      @conditions = conditions
      @block = block

      check_conditions!
    end

    def grant?
      @grant
    end

    # A regra vale para esta consulta?
    def match?(action, subject, args)
      match_action?(action) && match_subject?(subject) && match_conditions?(subject, args)
    end

    private

    def check_conditions!
      raise ArgumentError, "use either conditions or a block, not both" if @conditions.any? && @block

      nested = @conditions.select { |_name, expected| expected.is_a?(Hash) }.keys
      raise ArgumentError, "nested conditions aren't supported, use a block: #{nested.inspect}" if nested.any?
    end

    def match_action?(action)
      @actions.include?(:manage) || @actions.include?(action)
    end

    def match_subject?(subject)
      @subjects.any? do |own|
        next true if own == :all || own == subject

        own.is_a?(Module) && (kind_of_module?(subject, own) || sti_parent?(subject, own))
      end
    end

    # Uma instância do módulo, ou uma classe que descende dele
    def kind_of_module?(subject, mod)
      subject.is_a?(mod) || (subject.is_a?(Module) && subject <= mod)
    end

    # A classe pai de um model com STI (herança em uma só tabela): parte dos seus registros é da subclasse.
    #
    # XXX: como no CanCanCan, só vale para o pai direto, e também para um `cannot`. Reconhece o ActiveRecord por este
    # método dele, para não depender da gem.
    def sti_parent?(subject, mod)
      mod.respond_to?(:descends_from_active_record?) && !mod.descends_from_active_record? && mod.superclass == subject
    end

    # XXX: uma classe não tem como ser testada. Um `can` com condição responde que algum registro pode ser alcançado, e
    # um `cannot` com condição não casa, porque não nega todos.
    def match_conditions?(subject, args)
      return true if @conditions.empty? && @block.nil?
      return grant? if subject.is_a?(Module)
      return @block.call(subject, *args) if @block

      @conditions.all? { |name, expected| match_value?(subject.public_send(name), expected) }
    end

    # Um symbol também casa com o texto equivalente, que é o que vem do banco
    def match_value?(value, expected)
      case expected
      when Range then expected.cover?(value)
      when Array then expected.any? { |item| match_value?(value, item) }
      when Symbol then value == expected || value == expected.to_s
      else value == expected
      end
    end
  end
end
