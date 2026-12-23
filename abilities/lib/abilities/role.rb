# frozen_string_literal: true

module Abilities
  # Um papel: um conjunto de regras (@see README.md)
  #
  #   class ReaderRole < Abilities::Role
  #     def initialize
  #       super
  #
  #       can :show, Book, &:published?
  #       audience :public, :all
  #     end
  #   end
  #
  # XXX: dentro de um papel, vale a última regra que casa com a ação e com o recurso.
  class Role
    # Um papel com as regras do bloco. Os argumentos são os do construtor.
    #
    #   Abilities::Role.build { can :read, :all }
    def self.build(*, **, &block)
      role = new(*, **)
      role.instance_eval(&block)

      role
    end

    # Concede ações em recursos. Cada um é um só ou uma lista.
    #
    #   can :read, :all
    #   can [:update, :destroy], Book, state: "draft"
    #   can(:show, Book) { |book| book.published? }
    def can(actions, subjects, **conditions, &block)
      rules << Rule.new(true, actions, subjects, conditions, block)
    end

    # Nega o que uma regra anterior deste papel concedeu. Os argumentos são os de `can`.
    def cannot(actions, subjects, **conditions, &block)
      rules << Rule.new(false, actions, subjects, conditions, block)
    end

    # Os outros argumentos são entregues ao bloco da regra, depois do recurso.
    def can?(action, subject, *args)
      action = action.to_sym
      rule = rules.reverse_each.find { |candidate| candidate.match?(action, subject, args) }

      rule ? rule.grant? : false
    end

    def cannot?(...)
      !can?(...)
    end

    # Retorna o recurso, ou levanta AccessDenied.
    def authorize!(action, subject, *args, message: nil)
      raise AccessDenied.new(message, action, subject, args) if cannot?(action, subject, *args)

      subject
    end

    # Concede uma audiência: que recorte do recurso o papel alcança.
    #
    #   audience :admin, :all
    #   audience :public, Book
    def audience(level, resource)
      can "audience:#{level}", resource
    end

    # Retira de um recurso uma audiência concedida antes.
    #
    # XXX: declare depois da concessão, porque vale a última regra. E só vale neste papel: outro ainda pode concedê-la.
    #
    #   audience :admin, :all
    #   revoke_audience :admin, Loan
    def revoke_audience(level, resource)
      cannot "audience:#{level}", resource
    end

    # O papel concede esta audiência?
    #
    # XXX: não teste `:all` como alternativa. Uma concessão para `:all` já vale para qualquer recurso, e o teste a mais
    # só teria efeito depois de `revoke_audience`, que ele anularia.
    def audience?(level, resource)
      can? "audience:#{level}", resource
    end

    private

    # XXX: criado no primeiro uso, porque uma subclasse pode ter um construtor que não chama `super`
    def rules
      @rules ||= []
    end
  end
end
