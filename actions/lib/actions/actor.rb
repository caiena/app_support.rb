# frozen_string_literal: true

module Actions
  # Expõe actions como métodos de um model:
  #
  #   class Book < ApplicationRecord
  #     include Actions::Actor
  #
  #     action :lend,   class_name: "LendBookAction",    as: :book
  #     action :search, class_name: "SearchBooksAction", as: :scope, on: :class
  #   end
  #
  #   book.lend(reader: "Ana")              # ou lend!
  #   Book.where(...).search(q: "Iracema")  # ou search!
  module Actor
    extend ActiveSupport::Concern

    # (uso interno) Junta os parâmetros de quem chamou aos do model, que vencem.
    #
    # XXX: com chaves string, os de quem chamou venceriam, porque o Params::Parser lê essas primeiro. E uma chave do
    # model que a action não declara é um erro: ignorada, uma busca com um `as:` errado retornaria todos os registros.
    # Como em `Action.call(nil)`, um `nil` de quem chamou equivale a nenhum parâmetro.
    def self.merge_params(action_class, params, model_params)
      model_params = model_params.symbolize_keys
      unknown = model_params.keys - action_class.params_schema.param_names
      raise ArgumentError, "#{action_class} doesn't declare the params #{unknown.inspect}" if unknown.any?

      (params || {}).symbolize_keys.merge(model_params)
    end

    class_methods do
      # Define `name`, que usa `call`, e `name!`, que usa `call!`.
      #
      # - class_name: resolvido a cada uso, porque as classes de uma aplicação Rails são recarregadas
      # - on: `:instance` ou `:class`
      # - as: o parâmetro que recebe o registro ou, em `on: :class`, a relation (`all`)
      # - args: no lugar de `as:`, uma lambda que recebe o registro ou a classe, e retorna um Hash de parâmetros
      def action(name, class_name:, on: :instance, as: nil, args: nil)
        owner = { instance: self, class: singleton_class }.fetch(on) do
          raise ArgumentError, "action #{name.inspect}: on: must be :instance or :class"
        end
        raise ArgumentError, "action #{name.inspect}: use either as: or args:, not both" if as && args

        args ||= lambda do |target|
          next {} unless as

          { as => on == :class ? target.all : target }
        end

        { name => :call, "#{name}!" => :call! }.each do |method_name, call|
          owner.define_method(method_name) do |params = {}|
            action_class = class_name.constantize
            action_class.public_send(call, Actor.merge_params(action_class, params, args.call(self)))
          end
        end
      end
    end
  end
end
