# frozen_string_literal: true

module Abilities
  # O erro de `authorize!`, com `action`, `subject`, `conditions` (os outros argumentos) e `message`.
  #
  # Sem uma mensagem, usa a de `unauthorized.default` no I18n.
  class AccessDenied < StandardError
    DEFAULT_MESSAGE = "You are not authorized to access this page."

    attr_reader :action, :subject, :conditions

    def initialize(message = nil, action = nil, subject = nil, conditions = nil) # rubocop:disable Metrics/ParameterLists
      @action = action
      @subject = subject
      @conditions = conditions

      super(message || I18n.t("unauthorized.default", default: DEFAULT_MESSAGE))
    end
  end
end
