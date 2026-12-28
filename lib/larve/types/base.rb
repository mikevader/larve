# frozen_string_literal: true

module Larve
  module Types
    # One type's handling of its cells. A run goes over all cells twice: #note sees every
    # original first, then, once the mappings are settled, #replace returns the new value.
    class Base
      attr_reader :context

      # Options a config may set on a column of this type.
      def self.options = []

      def self.check_options(_options) = nil

      def initialize(context)
        @context = context
      end

      def note(cell, record); end

      def replace(cell, record)
        raise NotImplementedError
      end

      # Whether a replacement equal to its own original is a defect.
      def must_change?(_cell) = true

      # Whether the value isn't what its type says, e.g. an AHV number with a wrong check digit.
      def broken?(_cell) = false
    end
  end
end
