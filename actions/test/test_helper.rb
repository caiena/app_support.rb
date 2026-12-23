# frozen_string_literal: true

# XXX: sem os plugins que outras gems instalam no Minitest. O do Rails carregaria o Rails, e a suíte precisa rodar sem
# ele.
ENV["MT_NO_PLUGINS"] = "1"

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "actions"
require "active_support/testing/constant_stubbing"
require "minitest/autorun"
