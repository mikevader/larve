# frozen_string_literal: true

module Larve
  module Types
    # Check digits of Swiss identifiers.
    module Swiss
      module_function

      # The last digit of an EAN-13: AHV numbers and GLNs carry it.
      def ean13_check_digit(first_twelve)
        sum = first_twelve.chars.each_with_index.sum { |digit, index| digit.to_i * (index.even? ? 1 : 3) }
        ((10 - (sum % 10)) % 10).to_s
      end

      def ean13(first_twelve) = first_twelve + ean13_check_digit(first_twelve)

      def ean13?(digits)
        digits.match?(/\A\d{13}\z/) && digits[-1] == ean13_check_digit(digits[0, 12])
      end

      def iban(country, account)
        format("%<country>s%<check>02d%<account>s", country:, account:, check: 98 - iban_remainder("#{account}#{country}00"))
      end

      def iban?(text)
        text.match?(/\A[A-Z]{2}\d{2}[A-Z0-9]{11,30}\z/) && iban_remainder(text[4..] + text[0, 4]) == 1
      end

      def iban_remainder(text)
        text.gsub(/[A-Z]/) { |letter| (letter.ord - 55).to_s }.to_i % 97
      end
      private_class_method :iban_remainder
    end
  end
end
