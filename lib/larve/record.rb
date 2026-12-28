# frozen_string_literal: true

module Larve
  # One value of an export, where it is and what the config says it is. Setting #value writes
  # through to the document it was read from.
  class Cell
    attr_reader :field, :place, :original, :rule, :value

    def initialize(field:, place:, value:, rule:, &sink)
      @field = field
      @place = place
      @original = @value = value
      @rule = rule
      @sink = sink
    end

    def value=(value)
      @value = value
      @sink.call(value)
    end

    def blank?
      Types::Text.blank?(original)
    end

    def inspect = "#<Larve::Cell #{field} #{place}>"
  end

  # Cells that belong together: a table's row, or one JSON object's own values. An object
  # inside another sees the outer one's cells, so an email in `contact` finds the name above it.
  class Record
    attr_reader :cells, :parent

    def initialize(cells, parent: nil)
      @cells = cells
      @parent = parent
    end

    # The record's first filled cell of the type, or the nearest outer record's.
    def find(type)
      cells.find { |cell| cell.rule.type == type && !cell.blank? } || parent&.find(type)
    end

    def inspect = "#<Larve::Record #{cells.size} cells>"
  end
end
