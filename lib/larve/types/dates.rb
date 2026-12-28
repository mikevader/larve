# frozen_string_literal: true

module Larve
  module Types
    # Moves a date in whatever form it comes: a Date, "21.06.1994", "1994-06-21T10:00:00Z",
    # an Excel serial or Unix time. The form and any time of day stay.
    module DateValue
      TIME = /(?:[T ]\d{1,2}:\d{2}(?::\d{2}(?:[.,]\d+)?)?\s*(?:Z|[+-]\d{2}:?\d{2})?)?/
      FORMS = [
        [ /\A(?<y>\d{4})(?<s1>[-\/.])(?<m>\d{1,2})(?<s2>[-\/.])(?<d>\d{1,2})(?<rest>#{TIME})\z/, %i[y m d] ],
        [ /\A(?<d>\d{1,2})(?<s1>\.\s?)(?<m>\d{1,2})(?<s2>\.\s?)(?<y>\d{4}|\d{2})(?<rest>#{TIME})\z/, %i[d m y] ],
        [ /\A(?<d>\d{1,2})(?<s1>[\/-])(?<m>\d{1,2})(?<s2>[\/-])(?<y>\d{4})(?<rest>#{TIME})\z/, %i[d m y] ],
        [ /\A(?<m>\d{1,2})(?<s1>\/)(?<d>\d{1,2})(?<s2>\/)(?<y>\d{4})(?<rest>#{TIME})\z/, %i[m d y] ],
        [ /\A(?<y>\d{4})(?<s1>)(?<m>\d{2})(?<s2>)(?<d>\d{2})(?<rest>)\z/, %i[y m d] ]
      ].freeze
      YEARS = (1850..2200)
      EXCEL_EPOCH = Date.new(1899, 12, 30)
      EXCEL_SERIALS = (1..109_574) # to 31.12.2199
      UNIX_SECONDS = (100_000_000..9_999_999_999)
      UNIX_MILLISECONDS = (100_000_000_000..9_999_999_999_999)

      module_function

      # The calendar date in the value, or nil when it holds none.
      def date(value)
        case value
        when DateTime, Time then value.to_date
        when Date then value
        when Numeric then number_date(value)
        else text_date(Text.clean(value))&.first
        end
      end

      # The value moved to another calendar date.
      def move(value, to)
        days = (to - date(value)).to_i
        case value
        when Time then value + (days * 86_400)
        when Date then value + days
        when Numeric then move_number(value, days)
        else move_text(Text.clean(value), to)
        end
      end

      def number_date(value)
        case value
        when 18_500_101..22_001_231 then text_date(value.to_i.to_s)&.first
        when EXCEL_SERIALS then EXCEL_EPOCH + value.floor
        when UNIX_SECONDS then Time.at(value).utc.to_date
        when UNIX_MILLISECONDS then Time.at(value / 1000).utc.to_date
        end
      end

      def move_number(value, days)
        case value
        when 18_500_101..22_001_231 then (number_date(value) + days).strftime("%Y%m%d").to_i
        when EXCEL_SERIALS then value + days
        when UNIX_SECONDS then value + (days * 86_400)
        else value + (days * 86_400_000)
        end
      end

      def text_date(text)
        FORMS.each do |pattern, order|
          match = pattern.match(text) or next
          year = full_year(match[:y])
          next unless YEARS.cover?(year) && Date.valid_date?(year, match[:m].to_i, match[:d].to_i)

          return [ Date.new(year, match[:m].to_i, match[:d].to_i), match, order ]
        end
        nil
      end

      def full_year(digits)
        return digits.to_i if digits.length == 4

        year = 2000 + digits.to_i
        year > Date.today.year + 1 ? year - 100 : year
      end

      def move_text(text, to)
        _, match, order = text_date(text)
        parts = order.map do |part|
          number = { y: to.year, m: to.month, d: to.day }.fetch(part)
          part == :y && match[:y].length == 2 ? format("%02d", number % 100) : number.to_s.rjust(match[part].length, "0")
        end
        "#{parts[0]}#{match[:s1]}#{parts[1]}#{match[:s2]}#{parts[2]}#{match[:rest]}"
      end
      private_class_method :number_date, :move_number, :text_date, :full_year, :move_text
    end

    # An invoice, order or payment date. All move back by the same whole weeks, so order,
    # intervals and weekdays stay.
    class BusinessDate < Base
      WEEKS = (4..52)

      def replace(cell, _record)
        date = DateValue.date(cell.original)
        return DateValue.move(cell.original, date - context.shift_days) if date

        invented(cell, Date.today - context.draw(:date, Text.key(cell.original)).int(1_000))
      end

      def broken?(cell) = DateValue.date(cell.original).nil?

      private

      # A value that holds no date gets one, in the kind of value it was.
      def invented(cell, date)
        cell.original.is_a?(Numeric) ? (date - DateValue::EXCEL_EPOCH).to_i : date.strftime("%d.%m.%Y")
      end
    end

    # Moves by one to six months, the same for the same date, so the age stays about right.
    class DateOfBirth < BusinessDate
      DAYS = (30..180)

      def note(cell, _record)
        date = DateValue.date(cell.original) or return
        context.needles.add_date(date)
      end

      def replace(cell, _record)
        date = DateValue.date(cell.original)
        draw = context.draw(:date_of_birth, date ? date.iso8601 : Text.key(cell.original))
        return invented(cell, Date.today - 7_300 - draw.int(18_000)) unless date

        days = draw.between(DAYS)
        later = date + days
        DateValue.move(cell.original, draw.int(2).zero? && later <= Date.today ? later : date - days)
      end
    end
  end
end
