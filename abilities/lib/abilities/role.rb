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
  # As regras (`can` e `cannot`) e as consultas (`can?`, `cannot?` e `authorize!`) são as do CanCanCan:
  # https://github.com/CanCanCommunity/cancancan/tree/develop/docs
  #
  # XXX: dentro de um papel, vale a última regra que casa com a ação e com o recurso.
  class Role
    include CanCan::Ability

    # Um papel com as regras do bloco. Os argumentos são os do construtor.
    #
    #   Abilities::Role.build { can :read, :all }
    def self.build(*, **, &block)
      role = new(*, **)
      role.instance_eval(&block)

      role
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
  end
end
