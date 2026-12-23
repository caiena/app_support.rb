# frozen_string_literal: true

module Models
  # Enumerações, como as do ActiveRecord
  #
  #   enum :state, { todo: "todo", wip: "wip", done: "done" }
  #
  # Define o atributo `state`, o método de classe `states` e, para cada chave, `todo?` e `todo!`.
  module Enums
    extend ActiveSupport::Concern

    class_methods do
      # Outras opções são aceitas, mas não têm efeito
      def enum(enum_name, enumeration = {}, **_options)
        enumeration = enumeration.with_indifferent_access

        define_singleton_method(enum_name.to_s.pluralize) { enumeration }

        attribute enum_name

        # Aceita uma chave ou um valor. Qualquer outra coisa vira `nil`.
        define_method("#{enum_name}=") do |value|
          super(enumeration.fetch(value) { value if enumeration.value?(value) })
        end

        enumeration.each_pair do |key, value|
          define_method("#{key}?") { send(enum_name) == value }
          define_method("#{key}!") { send("#{enum_name}=", value) }
        end
      end
    end
  end
end
