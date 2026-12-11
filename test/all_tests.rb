# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__)) unless $LOAD_PATH.include?(File.expand_path("../lib", __dir__))

require_relative "bildirim_test"
require_relative "matrix_test"
require_relative "decision_client_test"
require_relative "scorecard_test"
