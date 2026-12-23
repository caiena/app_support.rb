# frozen_string_literal: true

module Abilities
  # O que um ator pode fazer: a união dos seus papéis (@see README.md)
  #
  #   class ApplicationAbility < Abilities::Ability
  #     self.audiences = %i[public owner admin]
  #   end
  #
  #   ability = ApplicationAbility.new(roles: [ReaderRole.new, EditorRole.new])
  #   ability.can?(:update, book)
  #
  # É otimista: basta um papel permitir. O que um papel proíbe, outro ainda pode conceder.
  class Ability
    # A escala de audiências, da mais restrita à mais ampla. Só `max_audience` e `meet_audience` dependem dela.
    class_attribute :audiences, instance_accessor: false, instance_predicate: false

    attr_accessor :roles

    class << self
      # A mais restrita das duas audiências. Limita um pedido ao que o ator alcança, e nunca o amplia.
      def meet_audience(left, right)
        scale = audience_scale

        [left, right].min_by { |level| scale.index(level) }
      end

      # @api private
      def audience_scale
        audiences.presence || raise("#{self} has no audience scale: declare it with `self.audiences = [...]`")
      end
    end

    def initialize(roles:)
      @roles = roles
    end

    # Retorna `true`, ou levanta o erro do primeiro papel. Sem papéis, é sempre uma negativa.
    def authorize!(...)
      raise AccessDenied.new("Ability has no roles", ...) if roles.blank?

      error = nil

      roles.each do |role|
        role.authorize!(...)

        return true
      # XXX: qualquer erro, e não só uma negativa, leva ao próximo papel: ele ainda pode autorizar
      rescue => err
        error ||= err
      end

      raise error
    end

    def can?(...)
      roles.any? { |role| role.can?(...) }
    end

    # Só é verdadeiro se nenhum papel permitir.
    def cannot?(...)
      roles.all? { |role| role.cannot?(...) }
    end

    def audience?(...)
      roles.any? { |role| role.audience?(...) }
    end

    # A audiência mais ampla que o ator alcança neste recurso. Sem nenhuma concessão, é a mais restrita da escala.
    def max_audience(subject)
      scale = self.class.audience_scale

      scale.reverse.find { |level| audience?(level, subject) } || scale.first
    end
  end
end
