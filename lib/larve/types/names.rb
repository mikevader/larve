# frozen_string_literal: true

module Larve
  module Types
    # Shared by everything that carries a person's name. First and last names are mapped each
    # on their own, so "Daniel Roth" in one file still is "Daniel" and "Roth" of another.
    module Names
      PARTICLES = %w[von van de del della di du da dos la le zu zur zum].freeze
      LISTED_ATTEMPTS = 15
      SINGLE_NAME_ATTEMPTS = 60
      STEMS = %w[Aren Bir Blatt Breit Brunn Buch Dorn Eich Erl Esch Feld Flüh Gern Grün Hag Hald Hasl Held Hirz Hoch Hof Holz
                 Horn Kalt Kirch Kreuz Lang Laub Lind Loch Matt Moos Mühl Neu Nuss Ober Rain Reb Ried Ror Rot Rüti Sand
                 Schatt Schön See Sonn Stein Stock Tann Tobel Unter Wald Wart Weid Wies Wild Winkel Wyl Zell].freeze
      ENDINGS = %w[acher auer bacher bauer baumer berger brunner egger eggen halder hauser hofer holzer huber
                   inger isser matter meier mann mattli moser reuter rieder stetter thaler walder wiler].freeze

      module_function

      def first_name_mapping(keyed)
        Mapping.new(:first_name, keyed, key_of: Text.method(:key)) do |draw, key, attempt|
          from(Data.first_names.fetch(Data.gender_of(key)), draw, attempt)
        end
      end

      def last_name_mapping(keyed)
        Mapping.new(:last_name, keyed, key_of: Text.method(:key)) do |draw, _key, attempt|
          next composed(draw) if (LISTED_ATTEMPTS...SINGLE_NAME_ATTEMPTS).cover?(attempt)

          from(Data.last_names, draw, attempt)
        end
      end

      # A long customer list holds most common surnames itself. Composed ones, "Lindegger", still
      # look like names where a double name for everybody would not.
      def composed(draw) = "#{draw.pick(STEMS)}#{draw.pick(ENDINGS)}"

      # One name, or a double name once single ones run short.
      def from(names, draw, attempt)
        return draw.pick(names) if attempt < SINGLE_NAME_ATTEMPTS

        first = draw.pick(names)
        "#{first}-#{draw.pick(names - [ first ])}"
      end

      # [first name, last name] of a full name; either may be nil. Where a word belongs is
      # looked up in the run's own first and last name columns, then guessed.
      def split(value, order:, first_names:, last_names:)
        text = Text.clean(value)
        if text.include?(",")
          last, first = text.split(",", 2).map(&:strip)
          return [ first, last ].map { |part| part unless Text.blank?(part) }
        end

        words = text.split
        return [ nil, words.first ] if words.size < 2

        splits = (1...words.size).map { |at| [ words[0...at].join(" "), words[at..].join(" ") ] }
        splits.each(&:reverse!) if order == "last_first"
        splits.find { |one, other| first_names.include?(Text.key(one)) && last_names.include?(Text.key(other)) } ||
          guess(words, splits, order)
      end

      def guess(words, splits, order)
        return splits[words.take_while { |word| PARTICLES.include?(word.downcase) }.size.clamp(0, splits.size - 1)] if order == "last_first"

        particle = words.drop(1).index { |word| PARTICLES.include?(word.downcase) }
        splits[particle || -1]
      end
      private_class_method :from, :composed, :guess
    end

    class FirstName < Base
      def note(cell, _record) = context.note_name(:first_name, cell.original)

      def replace(cell, _record)
        Text.like(cell.original, context.mapping(:first_name)[Text.key(cell.original)])
      end
    end

    class LastName < Base
      def note(cell, _record) = context.note_name(:last_name, cell.original)

      def replace(cell, _record)
        Text.like(cell.original, context.mapping(:last_name)[Text.key(cell.original)])
      end
    end

    # Both names in one value, "Daniel Roth", or "Roth Daniel" with `order: last_first`. With a
    # comma the last name always comes first.
    class FullName < Base
      ORDERS = %w[first_last last_first].freeze

      def self.options = %w[order]

      def self.check_options(options)
        return if options["order"].nil? || ORDERS.include?(options["order"])

        raise Error, "order is one of #{ORDERS.join(", ")}"
      end

      def self.order(cell) = cell.rule.options.fetch("order", ORDERS.first)

      def note(cell, _record) = context.note_full_name(cell.original, self.class.order(cell))

      def replace(cell, _record)
        first, last = context.split_name(cell.original, self.class.order(cell))
        first &&= context.mapping(:first_name)[Text.key(first)]
        last &&= context.mapping(:last_name)[Text.key(last)]
        name =
          if Text.clean(cell.original).include?(",") then [ last, first ].compact.join(", ")
          elsif self.class.order(cell) == "last_first" then [ last, first ].compact.join(" ")
          else [ first, last ].compact.join(" ")
          end
        Text.like(cell.original, name)
      end
    end

    # A company that has to go, such as the customer's own.
    class Organization < Base
      PATTERNS = [ "%s AG", "%s GmbH", "%s & Partner", "Atelier %s" ].freeze

      def self.mapping(keyed)
        Mapping.new(:organization, keyed, key_of: Text.method(:key)) do |draw, _key, _attempt|
          format(draw.pick(PATTERNS), draw.pick(Data.last_names))
        end
      end

      def note(cell, _record)
        context.mapping(:organization).note(Text.key(cell.original))
        context.needles.add_words(cell.original)
      end

      def replace(cell, _record)
        Text.like(cell.original, context.mapping(:organization)[Text.key(cell.original)])
      end
    end
  end
end
