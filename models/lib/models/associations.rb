# frozen_string_literal: true

module Models
  # Associações com outros objetos em memória, criados a partir de um Hash
  #
  #   class Book < Models::Model
  #     belongs_to :author, class_name: "Person"
  #     has_one :cover
  #     has_many :chapters
  #   end
  #
  # - `class_name:` é um texto, resolvido a cada escrita. Sem ele, a classe vem do nome da associação, no singular.
  # - `foreign_key:` é aceito, mas não tem efeito: a associação não lê nem escreve a chave estrangeira.
  module Associations
    extend ActiveSupport::Concern

    class << self
      def class_for(association_name, class_name)
        # XXX: String#classify transforma plural em singular!
        (class_name.presence || association_name.to_s.classify).constantize
      end

      # Um Array só com instâncias é usado como está, sem uma cópia
      def cast_all(values, klass)
        return values if !values.empty? && values.all? { |value| value.is_a?(klass) }

        builder = klass <= Model && klass.respond_to?(:build) ? :build : :new
        values.map { |value| value.is_a?(klass) ? value : klass.public_send(builder, value) }
      end
    end

    class_methods do # rubocop:disable Metrics/BlockLength
      def alias_association(alias_name, original_name)
        alias_method "#{alias_name}=", "#{original_name}="
        alias_method alias_name, original_name
      end

      def belongs_to(association_name, class_name: nil, foreign_key: nil) # rubocop:disable Lint/UnusedMethodArgument
        variable = "@#{association_name}"

        define_method("#{association_name}=") do |value|
          klass = Associations.class_for(association_name, class_name)
          value = case value
                  when nil, klass then value
                  else klass.new(value)
                  end

          instance_variable_set(variable, value)
        end

        define_method(association_name) { instance_variable_get(variable) }
      end

      def has_one(...) # rubocop:disable Naming/PredicatePrefix
        belongs_to(...)
      end

      # Se a classe é um Models::Model com um método `build`, ele é usado no lugar de `new`: serve para escolher a
      # subclasse de cada item.
      def has_many(association_name, class_name: nil, foreign_key: nil) # rubocop:disable Lint/UnusedMethodArgument, Naming/PredicatePrefix
        variable = "@#{association_name}"

        define_method("#{association_name}=") do |values|
          klass = Associations.class_for(association_name, class_name)
          values = case values
                   when nil then []
                   when Array then Associations.cast_all(values, klass)
                   else
                     raise ArgumentError, "has_many association \"#{association_name}\" cannot be set with type " \
                                          "#{values.class.name} - only nil and Array allowed"
                   end

          instance_variable_set(variable, values)
        end

        define_method(association_name) do
          instance_variable_get(variable) || instance_variable_set(variable, [])
        end
      end
    end
  end
end
