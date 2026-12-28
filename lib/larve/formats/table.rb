# frozen_string_literal: true

module Larve
  module Formats
    # Rows of cells under a header row: a CSV file or one sheet of a workbook.
    class Table
      attr_reader :label, :rows

      # `titles` are texts outside the rows that stay, such as the sheet's name.
      def initialize(label, rows, titles: [])
        @label = label
        @rows = rows
        @titles = titles
      end

      def empty? = rows.all? { |row| row.all? { |value| Types::Text.blank?(value) } }

      def fields(config) = columns(config).compact.uniq

      def records(config)
        columns = columns(config)
        rows.each_with_index.drop(config.header_row).map do |row, index|
          cells = columns.each_with_index.filter_map do |field, at|
            next if field.nil?

            Cell.new(field:, place: "row #{index + 1}", value: row[at], rule: config.rule(field)) { |value| row[at] = value }
          end
          Record.new(cells)
        end
      end

      # Clears what stands above the header, unless the config keeps it.
      def prepare(config)
        return if config.preamble == "keep"

        rows.first(config.header_row - 1).each { |row| row.map! { nil } }
      end

      def loose_texts(config)
        above = rows.first(config.header_row - 1).flatten.reject { |value| Types::Text.blank?(value) }
        @titles.map { |title| [ "its name", title ] } + above.map { |value| [ "above the header", value ] }
      end

      private

      # The field of each column; nil for one without a header or any value. A value under no
      # header gets a name no config has, so the run refuses it.
      def columns(config)
        @columns ||= {}
        @columns[config.header_row] ||= begin
          header = rows[config.header_row - 1] || []
          width = rows.drop(config.header_row - 1).map(&:size).max || 0
          Array.new(width) do |at|
            next Types::Text.clean(header[at]) unless Types::Text.blank?(header[at])

            "column #{at + 1} (no header)" if rows.drop(config.header_row).any? { |row| !Types::Text.blank?(row[at]) }
          end
        end
      end
    end
  end
end
