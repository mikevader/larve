# frozen_string_literal: true

require "csv"

module Larve
  module Formats
    # A CSV file. Encoding (UTF-8 with or without byte order mark, or Windows-1252), separator,
    # line ends and quoting are written as they were read.
    class Csv
      BOM = "\xEF\xBB\xBF".b
      SEPARATORS = [ ";", ",", "\t", "|" ].freeze

      attr_reader :parts

      def initialize(bytes, name)
        text = decode(bytes.b, name)
        @line_end = text[/\r\n|\n|\r/] || "\n"
        @ends_with_line_end = text.end_with?(@line_end)
        @separator = SEPARATORS.max_by { |separator| text.each_line.first(20).sum { |line| line.count(separator) } }
        @quoted = text.match?(/\A(?:"(?:[^"]|"")*"(?:#{Regexp.escape(@separator)}|\r?\n|\r|\z))+/) && !text.each_line.first.to_s.match?(/(?:\A|#{Regexp.escape(@separator)})[^"#{Regexp.escape(@separator)}\r\n]/)
        rows = ::CSV.parse(text, col_sep: @separator, row_sep: @line_end)
        @parts = [ Table.new(name, rows) ]
      rescue ::CSV::MalformedCSVError => e
        raise Error, "#{name} is not valid CSV near line #{e.line_number}"
      end

      def dump
        text = ::CSV.generate(col_sep: @separator, row_sep: @line_end, force_quotes: @quoted) do |csv|
          parts.first.rows.each { |row| csv << row }
        end
        text = text.delete_suffix(@line_end) unless @ends_with_line_end
        @bom + text.encode(@encoding, undef: :replace, replace: "?").b
      end

      private

      def decode(bytes, name)
        raise Error, "#{name} is UTF-16; save it as UTF-8 first" if bytes.start_with?("\xFF\xFE".b, "\xFE\xFF".b)

        @bom = bytes.start_with?(BOM) ? BOM : "".b
        text = bytes.delete_prefix(BOM).force_encoding(Encoding::UTF_8)
        @encoding = text.valid_encoding? ? Encoding::UTF_8 : Encoding::Windows_1252
        return text if text.valid_encoding?

        text.force_encoding(Encoding::Windows_1252).encode(Encoding::UTF_8, undef: :replace)
      end
    end
  end
end
