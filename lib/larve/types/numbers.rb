# frozen_string_literal: true

module Larve
  module Types
    # A Swiss social security number (AHV-Nummer): 756, nine digits and a check digit.
    class Ahv < Base
      def self.mapping(keyed)
        Mapping.new(:ahv, keyed, key_of: method(:key)) { |draw, _key, _attempt| Swiss.ean13("756#{draw.digits(9)}") }
      end

      def self.key(value)
        digits = Text.digits(value)
        digits.length == 13 ? digits : "text:#{Text.key(value)}"
      end

      def note(cell, _record)
        context.mapping(:ahv).note(self.class.key(cell.original))
        context.needles.add_digits(Text.digits(cell.original))
      end

      def replace(cell, _record)
        number = context.mapping(:ahv)[self.class.key(cell.original)]
        return Text.cast(cell.original, Text.fill_digits(cell.original, number)) if formatted?(cell)

        "#{number[0, 3]}.#{number[3, 4]}.#{number[7, 4]}.#{number[11, 2]}"
      end

      def broken?(cell)
        digits = Text.digits(cell.original)
        !(formatted?(cell) && digits.start_with?("756") && Swiss.ean13?(digits))
      end

      private

      def formatted?(cell) = Text.clean(cell.original).match?(/\A\d[\d. -]*\d\z/) && Text.digits(cell.original).length == 13
    end

    # A Swiss GLN: 7601, eight digits and a check digit.
    class Gln < Base
      def self.mapping(keyed)
        Mapping.new(:gln, keyed, key_of: Text.method(:key)) { |draw, _key, _attempt| Swiss.ean13("7601#{draw.digits(8)}") }
      end

      def self.key(value)
        digits = Text.digits(value)
        digits.length == 13 ? digits : "text:#{Text.key(value)}"
      end

      def note(cell, _record)
        context.mapping(:gln).note(self.class.key(cell.original))
        context.needles.add_digits(Text.digits(cell.original))
      end

      def replace(cell, _record)
        Text.cast(cell.original, context.mapping(:gln)[self.class.key(cell.original)])
      end

      def broken?(cell) = !Swiss.ean13?(Text.clean(cell.original).delete(" ."))
    end

    # A Swiss IBAN with a valid check sum. A QR-IBAN stays one.
    class Iban < Base
      # Clearing numbers of large banks; the account behind them is invented.
      BANKS = %w[00230 00700 00762 09000].freeze
      QR = (30_000..31_999)

      def self.mapping(keyed)
        Mapping.new(:iban, keyed, key_of: method(:key)) do |draw, key, _attempt|
          bank = qr?(key) ? draw.between(QR).to_s : draw.pick(BANKS)
          Swiss.iban("CH", "#{bank}#{draw.digits(12)}")
        end
      end

      def self.key(value) = Text.clean(value).delete("^A-Za-z0-9").upcase.then { |text| text.empty? ? Text.key(value) : text }
      def self.qr?(key) = key.match?(/\A(CH|LI)/) && QR.cover?(key[4, 5].to_i)

      def note(cell, _record)
        context.mapping(:iban).note(self.class.key(cell.original))
        context.needles.add_digits(Text.digits(cell.original))
        context.needles.add_words(self.class.key(cell.original))
      end

      def replace(cell, _record)
        iban = context.mapping(:iban)[self.class.key(cell.original)]
        Text.clean(cell.original).include?(" ") ? iban.scan(/.{1,4}/).join(" ") : iban
      end

      def broken?(cell) = !Swiss.iban?(self.class.key(cell.original))
    end

    # Any other identifier: invoice, customer or order numbers, UUIDs. Letters become letters
    # and digits digits; a year between separators stays, as does a `prefix` the config names:
    # "2026-0004" becomes "2026-0731". The same value is the same in every column and file, so
    # a payment still finds its invoice.
    class Number < Base
      UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
      YEAR = /\A(19|20)\d\d\z/

      def self.options = %w[prefix]

      def self.check_options(options)
        return if options["prefix"].nil? || options["prefix"].is_a?(String)

        raise Error, "prefix is text"
      end

      # Few digits leave few numbers: "7" has nine, all of which may be originals. So after some
      # tries another original will do (never the value's own), and later a longer number.
      def self.mapping(keyed, prefixes)
        Mapping.new(:number, keyed, key_of: Text.method(:key), avoid_originals: 20) do |draw, key, attempt|
          next uuid(draw) if key.match?(UUID)

          prefix = prefixes.select { |text| key.start_with?(text) }.max_by(&:length).to_s
          prefix + scramble(key.delete_prefix(prefix), draw) + draw.digits([ (attempt - 40) / 20, 0 ].max)
        end
      end

      def self.uuid(draw)
        hex = Array.new(32) { draw.int(16).to_s(16) }.join
        "#{hex[0, 8]}-#{hex[8, 4]}-4#{hex[13, 3]}-#{draw.pick(%w[8 9 a b])}#{hex[17, 3]}-#{hex[20, 12]}"
      end

      def self.scramble(text, draw)
        tokens = text.scan(/\d+|\p{L}+|[^\d\p{L}]+/)
        years = tokens.count { |token| token.match?(/\d/) } > 1
        scrambled = tokens.map do |token|
          case token
          when YEAR then years ? token : number(token, draw)
          when /\d/ then number(token, draw)
          when /\p{L}/ then Array.new(token.length) { (97 + draw.int(26)).chr }.join
          else token
          end
        end.join
        scrambled.match?(/[\da-z]/) ? scrambled : draw.digits(6)
      end

      def self.number(token, draw)
        token.start_with?("0") || token.empty? ? draw.digits(token.length) : "#{1 + draw.int(9)}#{draw.digits(token.length - 1)}"
      end
      private_class_method :uuid, :scramble, :number

      def note(cell, _record)
        context.prefixes << Text.key(cell.rule.options["prefix"]) if cell.rule.options["prefix"]
        context.mapping(:number).note(Text.key(cell.original))
        context.needles.add_words(cell.original)
      end

      # The mapping works in lower case; the original says which letters were capitals.
      def replace(cell, _record)
        original = Text.clean(cell.original)
        number = context.mapping(:number)[Text.key(original)]
        number = number.upcase if original.match?(/\p{Lu}/) && !original.match?(/\p{Ll}/)
        prefix = cell.rule.options["prefix"].to_s
        number = prefix + number[prefix.length..] if !prefix.empty? && Text.key(original).start_with?(Text.key(prefix))
        Text.cast(cell.original, number)
      end
    end
  end
end
