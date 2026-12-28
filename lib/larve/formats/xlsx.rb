# frozen_string_literal: true

require "rubyXL"
require "rubyXL/convenience_methods"

module Larve
  module Formats
    # An Excel workbook, every sheet a table. The output is a new workbook holding only values
    # and number formats: comments, document properties, hidden caches and the original's text
    # table can carry names, and none of them are copied. A formula becomes its last result.
    class Xlsx
      attr_reader :parts

      def initialize(bytes, name)
        book = RubyXL::Parser.parse_buffer(bytes)
        @date1904 = book.date1904
        @sheets = book.worksheets.grep(RubyXL::Worksheet).map do |sheet|
          values, formats = read(sheet)
          [ sheet.sheet_name, formats, Table.new("#{name}, sheet #{sheet.sheet_name.inspect}", values, titles: [ sheet.sheet_name ]) ]
        end
        @parts = @sheets.map(&:last).reject(&:empty?)
      end

      def dump
        book = RubyXL::Workbook.new
        book.worksheets.clear
        @sheets.each do |sheet_name, formats, table|
          sheet = book.add_worksheet(sheet_name)
          table.rows.each_with_index do |row, row_index|
            row.each_with_index { |value, column| write(sheet, row_index, column, value, formats[[ row_index, column ]]) }
          end
        end
        book.stream.string
      end

      private

      def read(sheet)
        formats = {}
        rows = sheet.sheet_data.rows.each_with_index.map do |row, row_index|
          next [] unless row

          (row.cells || []).each_with_index.map do |cell, column|
            next unless cell

            format = cell.number_format&.format_code
            formats[[ row_index, column ]] = format if format && format != "General"
            boolean?(cell) ? cell.raw_value.to_s == "1" : cell.value
          end
        end
        width = rows.map(&:size).max || 0
        [ rows.map { |row| row + Array.new(width - row.size) }, formats ]
      end

      def boolean?(cell) = cell.datatype == RubyXL::DataType::BOOLEAN && !cell.raw_value.nil?

      def write(sheet, row, column, value, format)
        return if value.nil?

        format ||= "yyyy-mm-dd" if value.is_a?(Date)
        cell = sheet.add_cell(row, column, value)
        cell.set_number_format(format) if format
      end
    end
  end
end
