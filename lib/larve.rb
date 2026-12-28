# frozen_string_literal: true

require "bigdecimal"
require "date"
require "json"
require "openssl"
require "securerandom"
require "set"
require "yaml"

require_relative "larve/version"
require_relative "larve/data"
require_relative "larve/keyed"
require_relative "larve/mapping"
require_relative "larve/record"
require_relative "larve/types"
require_relative "larve/context"
require_relative "larve/config"
require_relative "larve/config_set"
require_relative "larve/formats"
require_relative "larve/leak_check"
require_relative "larve/report"
require_relative "larve/run"
require_relative "larve/draft"

# Puts a mask on an export: every personal value is replaced by an invented one that is valid
# and fits its surroundings, and equal values stay equal across all files of a run.
module Larve
  # What went wrong, in words that are safe in a log: a message names a file, a place and a
  # column, never a value.
  class Error < StandardError; end
end
