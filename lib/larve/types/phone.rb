# frozen_string_literal: true

module Larve
  module Types
    # A Swiss number in the original's formatting: mobile stays mobile, landline landline. The
    # same number is recognised however it is written. A foreign or unreadable one becomes a
    # Swiss mobile number.
    class Phone < Base
      MOBILE = %w[75 76 77 78 79].freeze
      LANDLINE = %w[21 22 24 26 27 31 32 33 34 41 43 44 52 55 56 61 62 71 81 91].freeze

      def self.mapping(keyed)
        Mapping.new(:phone, keyed, key_of: method(:key)) do |draw, key, _attempt|
          prefix = LANDLINE.include?(key[0, 2]) && key.match?(/\A\d{9}\z/) ? LANDLINE : MOBILE
          "#{draw.pick(prefix)}#{2 + draw.int(8)}#{draw.digits(6)}"
        end
      end

      # The nine digits after the country code or the leading zero, or nil.
      def self.national(value)
        digits = Text.digits(Text.clean(value).sub("(0)", ""))
        digits[/\A(?:0041|41|0)([1-9]\d{8})\z/, 1] || digits[/\A[1-9]\d{8}\z/]
      end

      def self.key(value)
        digits = Text.digits(value)
        national(value) || (digits.empty? ? "text:#{Text.key(value)}" : "digits:#{digits}")
      end

      def note(cell, _record)
        context.mapping(:phone).note(self.class.key(cell.original))
        context.needles.add_digits(self.class.national(cell.original) || Text.digits(cell.original))
      end

      def replace(cell, _record)
        number = context.mapping(:phone)[self.class.key(cell.original)]
        return Text.cast(cell.original, Text.fill_digits(cell.original, number)) if self.class.national(cell.original)

        "+41 #{number[0, 2]} #{number[2, 3]} #{number[5, 2]} #{number[7, 2]}"
      end

      def broken?(cell)
        return false if self.class.national(cell.original)

        !Text.clean(cell.original).match?(/\A(\+|00)[\d\s().\/-]{8,}\z/)
      end
    end
  end
end
