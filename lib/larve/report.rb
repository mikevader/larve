# frozen_string_literal: true

module Larve
  # What a run did, without a single value.
  class Report
    Part = Struct.new(:label, :config, :records, :replaced, :kept, :broken, :chance)

    attr_reader :parts

    def initialize(parts)
      @parts = parts
    end

    def to_s
      parts.map { |part| describe(part) }.join("\n")
    end

    private

    def describe(part)
      lines = [ "#{part.label} (#{part.config}): #{count(part.records, "record")}" ]
      lines << "  replaced: #{list(part.replaced)}" if part.replaced.any?
      lines << "  kept:     #{part.kept.join(", ")}" if part.kept.any?
      lines << "  invalid originals, replaced by valid values: #{list(part.broken)}" if part.broken.any?
      lines << "  warning, short values that also stand in kept columns: #{list(part.chance)}" if part.chance.any?
      lines.join("\n")
    end

    def list(counts) = counts.map { |field, number| "#{field} #{number}" }.join(", ")
    def count(number, noun) = "#{number} #{noun}#{"s" unless number == 1}"
  end
end
