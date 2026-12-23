# frozen_string_literal: true

require_relative "test_helper"

describe Abilities::AccessDenied do

  # XXX: uma subclasse não capturaria o erro que o CanCanCan levanta
  it "is the class of CanCanCan's error" do
    _(Abilities::AccessDenied).must_be_same_as CanCan::AccessDenied
  end

  it "has the message, the action and the subject" do
    error = Abilities::AccessDenied.new("No loans", :lend, :book)

    _([error.message, error.action, error.subject]).must_equal ["No loans", :lend, :book]
    _(Abilities::AccessDenied.new(nil, :lend, :book).message)
      .must_equal "You are not authorized to access this page."
  end

end
