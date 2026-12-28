# frozen_string_literal: true

module Larve
  # Searches a finished output for the originals. Two things count as a leak: a replaced cell
  # that still holds its own original, and an original standing in a value that was kept, such
  # as a name in a status column. An original with fewer than four letters or six digits also
  # turns up by chance, so it only counts as a warning.
  module LeakCheck
    # The originals, in the forms they are looked for.
    class Needles
      attr_reader :strong, :weak, :numbers, :longest

      def initialize
        @strong = Set.new
        @weak = Set.new
        @numbers = Set.new
        @longest = 1
      end

      def self.words(text) = text.to_s.unicode_normalize(:nfc).downcase.scan(/[\p{L}\p{M}\d]+/)

      def add_words(value)
        words = self.class.words(value)
        return if words.empty?

        letters = words.join
        weak_value = letters.match?(/\A\d+\z/) ? letters.length < 6 : letters.length < 4
        (weak_value ? weak : strong) << words.join(" ")
        @longest = [ longest, words.size ].max
      end

      # A number that is found whatever stands between its digits.
      def add_digits(digits)
        numbers << digits if digits.length >= 8
      end

      def add_date(date)
        add_words(date.iso8601)
        add_words(date.strftime("%d.%m.%Y"))
        add_words(date.strftime("%-d.%-m.%Y"))
      end

      # :strong, :weak or nil
      def found_in(value)
        text = value.is_a?(Date) ? value.strftime("%Y-%m-%d") : value.to_s
        return :strong if number_in?(text)

        words = self.class.words(text)
        found = nil
        words.each_index do |start|
          (1..[ longest, words.size - start ].min).each do |length|
            phrase = words[start, length].join(" ")
            return :strong if strong.include?(phrase)

            found = :weak if weak.include?(phrase)
          end
        end
        found
      end

      def inspect = "#<Larve::LeakCheck::Needles>"

      private

      def number_in?(text)
        text.scan(/\d[\d\s.\-\/()']*\d/).any? do |run|
          digits = run.delete("^0-9")
          numbers.include?(digits) || (digits.length > 9 && numbers.include?(digits[-9..]))
        end
      end
    end

    module_function

    # Raises on a leak. Returns how often a weak original was seen, by column.
    #
    # `before` and `after` are [part, config, records] of the input and of the output read
    # again; `filename` is part of the output too.
    def call(filename, before, after, context)
      raise Error, "#{filename}: its name holds a value the run replaces; rename it first" if context.needles.found_in(File.basename(filename, ".*")) == :strong
      raise Error, "#{filename}: the output has other parts than the input" unless before.map { |_, _, records| records.map { |record| record.cells.size } } == after.map { |_, _, records| records.map { |record| record.cells.size } }

      warnings = Hash.new(0)
      before.zip(after).each do |(_, _, old), (part, config, new)|
        check_loose_texts(part, config, context)
        old.zip(new).each { |old_record, new_record| check_record(part, old_record, new_record, context, warnings) }
      end
      warnings
    end

    def check_loose_texts(part, config, context)
      part.loose_texts(config).each do |where, text|
        raise Error, "#{part.label}: #{where} holds a value the run replaces" if context.needles.found_in(text) == :strong
      end
    end

    def check_record(part, old_record, new_record, context, warnings)
      old_record.cells.zip(new_record.cells).each do |old, new|
        next if old.blank?

        where = "#{part.label}, #{old.place}, #{old.field}"
        if context.type(old.rule.type).must_change?(old)
          raise Error, "#{where}: still holds the original value" if Types::Text.key(old.original) == Types::Text.key(new.value)
        elsif old.rule.type == "keep" && old.rule.options.fetch("leak_check", true)
          case context.needles.found_in(new.value)
          when :strong then raise Error, "#{where}: a kept column holds a value that is replaced elsewhere; replace the column, or set leak_check: false on it if that is intended"
          when :weak then warnings[old.field] += 1
          end
        end
      end
    end
    private_class_method :check_loose_texts, :check_record
  end
end
