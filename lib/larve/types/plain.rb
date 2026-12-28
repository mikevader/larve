# frozen_string_literal: true

module Larve
  module Types
    # The value stays. `leak_check: false` exempts the column from the search for originals.
    class Keep < Base
      def self.options = %w[leak_check]

      def self.check_options(options)
        return if [ nil, true, false ].include?(options["leak_check"])

        raise Error, "leak_check is true or false"
      end

      def replace(cell, _record) = cell.original
      def must_change?(_cell) = false
    end

    # Free text goes: a name in it can't be found reliably.
    class Blank < Base
      def replace(cell, _record) = cell.original.is_a?(String) ? "" : nil
    end

    # Free text becomes harmless text of about the same length.
    class Filler < Base
      SENTENCES = [
        "Dies ist ein Beispieltext.", "Hier steht eine Bemerkung.", "Der Inhalt wurde ersetzt.",
        "Keine weiteren Angaben.", "Der Text dient nur der Darstellung.", "Alles verlief wie geplant."
      ].freeze

      def replace(cell, _record)
        original = Text.clean(cell.original)
        draw = context.draw(:filler, original)
        text = draw.pick(SENTENCES)
        text = "#{text} #{draw.pick(SENTENCES)}" while text.length < original.length
        text
      end
    end
  end
end
