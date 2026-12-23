# frozen_string_literal: true

require_relative "test_helper"

describe Abilities::AccessDenied do

  it "has the message, the action and the subject" do
    error = Abilities::AccessDenied.new("No loans", :lend, :book)

    _([error.message, error.action, error.subject]).must_equal ["No loans", :lend, :book]
    _(Abilities::AccessDenied.new(nil, :lend, :book).message)
      .must_equal "You are not authorized to access this page."
  end

  it "has the default message of the application, in I18n" do
    I18n.backend.store_translations :xx, unauthorized: { default: "Ação não autorizada" }
    allowed = I18n.enforce_available_locales
    I18n.enforce_available_locales = false

    I18n.with_locale(:xx) do
      _(Abilities::AccessDenied.new.message).must_equal "Ação não autorizada"
      _(Abilities::AccessDenied.new("No loans").message).must_equal "No loans"
    end
  ensure
    I18n.enforce_available_locales = allowed
  end

end
