# frozen_string_literal: true

module Topolint
  # A message of a validation result (same shape as netomox CheckResult messages)
  Message = Struct.new(:severity, :path, :message, keyword_init: true)

  # Result of a validation
  class Result
    CHECKUP = 'yang schema check'

    attr_reader :messages
    # @return [String, nil] converted data (only by a conversion of valid data)
    attr_reader :output

    def initialize(messages = [], output: nil)
      @messages = messages
      @output = output
    end

    def valid?
      @messages.empty?
    end

    def to_h
      { checkup: CHECKUP, messages: @messages.map(&:to_h) }
    end
  end
end
