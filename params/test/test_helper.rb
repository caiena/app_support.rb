# frozen_string_literal: true

# XXX: sem os plugins que outras gems instalam no Minitest. O do Rails carregaria o Rails, e a suíte precisa rodar sem
# ele.
ENV["MT_NO_PLUGINS"] = "1"

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "params"
require "active_support/core_ext/hash/indifferent_access"
require "active_support/testing/constant_stubbing"
require "minitest/autorun"

# Um validator como os que uma aplicação define, para `http_url: true`
class HttpUrlValidator < ActiveModel::EachValidator
  def validate_each(record, attribute, value)
    record.errors.add(attribute, :invalid) unless value.start_with?("http://", "https://")
  end
end
