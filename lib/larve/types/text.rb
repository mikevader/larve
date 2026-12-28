# frozen_string_literal: true

module Larve
  module Types
    # Reading and rendering text values.
    module Text
      TRANSLITERATIONS = { "ä" => "ae", "ö" => "oe", "ü" => "ue", "ß" => "ss", "æ" => "ae", "œ" => "oe", "ø" => "o" }.freeze

      module_function

      def blank?(value)
        value.nil? || (value.is_a?(String) && value.match?(/\A[[:space:]]*\z/))
      end

      def clean(value)
        value = value.to_i if value.is_a?(Float) && value.finite? && value == value.floor
        text = value.to_s
        return text if text.ascii_only? && !text.match?(/\A\s|\s\z|\s\s|[^\S ]/)

        text.unicode_normalize(:nfc).gsub(/[[:space:]]+/, " ").strip
      end

      # What makes two spellings the same value: case, spacing and Unicode form don't count.
      def key(value)
        clean(value).downcase
      end

      def digits(value)
        clean(value).delete("^0-9")
      end

      # The replacement in the original's case: "MÜLLER" becomes "KELLER".
      def like(original, replacement)
        text = clean(original)
        return replacement unless text.match?(/\p{L}{2}/)
        return replacement.upcase if text == text.upcase
        return replacement.downcase if text == text.downcase

        replacement
      end

      # The original with its last digits replaced, so spaces, dots and dashes stay in place.
      def fill_digits(original, digits)
        rest = digits.chars
        clean(original).reverse.gsub(/\d/) { |digit| rest.pop || digit }.reverse
      end

      # A replacement in the type the original had: a number stays a number.
      def cast(original, replacement)
        case original
        when Integer, Float then replacement.match?(/\A(0|[1-9]\d*)\z/) ? replacement.to_i : replacement
        else replacement
        end
      end

      # Letters and digits only, for an email address.
      def ascii(text, umlauts: TRANSLITERATIONS)
        text.downcase.gsub(/[äöüßæœø]/) { |char| umlauts.fetch(char, char) }
            .unicode_normalize(:nfd).gsub(/\p{M}/, "").gsub(/[^a-z0-9-]/, "")
      end
    end
  end
end
