# frozen_string_literal: true

module Larve
  module Types
    # Money. It stays, or is multiplied by the run's `scale_amounts`. Text that is no amount is
    # blanked: a remark in an amount column would otherwise get through.
    class Amount < Base
      CURRENCY = /(?:CHF|EUR|Fr\.?|SFr\.?|€)?/i
      TEXT = /\A(?<before>#{CURRENCY}\s*[+-]?)(?<whole>\d{1,3}(?:(?<mark>['’ ,.])\d{3})(?:\k<mark>\d{3})*|\d+)(?:(?<point>[.,])(?<cents>\d+|-+|–))?(?<after>\s*#{CURRENCY})\z/i

      def replace(cell, _record)
        return "" if broken?(cell)
        return cell.original unless context.scale_amounts

        cell.original.is_a?(Numeric) ? scale_number(cell.original) : scale_text(Text.clean(cell.original))
      end

      def must_change?(_cell) = false

      def broken?(cell)
        !cell.original.is_a?(Numeric) && !Text.clean(cell.original).match?(TEXT)
      end

      private

      def scale(number, places) = BigDecimal((number * context.scale_amounts).round(places))

      def scale_number(number)
        scaled = scale(BigDecimal(number.to_s), 2)
        scaled.frac.zero? ? scaled.to_i : scaled.to_f
      end

      def scale_text(text)
        match = TEXT.match(text)
        cents = match[:cents].to_s
        places = cents.match?(/\d/) ? cents.length : 0
        number = BigDecimal("#{match[:whole].delete("^0-9")}.#{places.zero? ? 0 : cents}")
        whole, fraction = scale(number, places).to_s("F").split(".")
        whole = whole.gsub(/(\d)(?=(\d{3})+\z)/, "\\1#{match[:mark]}") if match[:mark]
        cents = fraction.to_s.ljust(places, "0")[0, places] if places.positive?
        "#{match[:before]}#{whole}#{match[:point]}#{cents}#{match[:after]}"
      end
    end
  end
end
