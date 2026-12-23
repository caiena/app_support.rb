# frozen_string_literal: true

module Models
  # Base dos models sem persistência: quase a mesma API do ActiveRecord, sobre o ActiveModel
  # (@see README.md)
  #
  #   class Book < Models::Model
  #     attribute :id, :integer
  #     attribute :title, :string
  #
  #     enum :state, { available: "available", lent: "lent" }
  #
  #     belongs_to :author, class_name: "Person"
  #   end
  #
  #   Book.new(title: "Iracema", state: :lent, author: { name: "José de Alencar" }, other: 1)
  #
  # Os tipos dos atributos são os do ActiveModel: https://api.rubyonrails.org/classes/ActiveModel/Type.html
  class Model
    class Error < StandardError; end

    include ActiveModel::Model
    include ActiveModel::Attributes
    include ActiveModel::Dirty
    include ActiveModel::Serializers::JSON

    include Enums
    include Associations

    # `title?`, como no ActiveRecord: o atributo está presente?
    attribute_method_suffix "?"

    class << self
      # Um `default:` que é um Array ou um Hash é copiado para cada instância. No ActiveModel, todas usariam o mesmo
      # objeto, e alterá-lo em uma mudaria as outras.
      def attribute(name, *args, **options)
        default = options[:default]
        options[:default] = -> { default.deep_dup } if default.is_a?(Array) || default.is_a?(Hash)

        super
      end

      # O texto de um valor de enum, ou `nil`: Book.human_enum_name(:state, :lent)
      def human_enum_name(name, value = nil)
        return unless value

        I18n.t("activerecord.enums.#{model_name.to_s.underscore}.#{name}.#{value}", default: nil)
      end
    end

    # Atributos desconhecidos são ignorados: um dado a mais na resposta de uma API não quebra quem a consome.
    def initialize(attrs = {})
      # XXX: `respond_to?` lê os atributos, então eles precisam existir antes de `super`, que os cria de novo
      @attributes = self.class._default_attributes.deep_dup

      super((attrs || {}).select { |name, _value| respond_to?(:"#{name}=") })
    end

    # Chama qualquer método público, e não só os leitores de atributos. Um nome desconhecido retorna `nil`.
    def [](name)
      send(name) if respond_to?(name)
    end

    # É um atributo, mesmo que sem valor?
    def key?(name)
      attributes.key?(name.to_s)
    end

    # A mesma classe e o mesmo `id`. Sem um `id`, um model só é igual a si mesmo.
    def ==(other)
      super || (other.instance_of?(self.class) && respond_to?(:id) && !id.nil? && other.id == id)
    end
    alias eql? ==

    # XXX: precisa concordar com `eql?`, para que `uniq` e as chaves de um Hash reconheçam models iguais
    def hash
      respond_to?(:id) && !id.nil? ? [self.class, id].hash : super
    end

    private

    def attribute?(name)
      send(name).present?
    end
  end
end
