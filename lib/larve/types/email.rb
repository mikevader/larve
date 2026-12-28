# frozen_string_literal: true

module Larve
  module Types
    # Always at example.com, which RFC 2606 reserves, so nothing can ever be delivered. An
    # address made of the person's name gets the name's replacement; any other gets a number.
    class Email < Base
      DOMAIN = "example.com"

      def self.mapping(keyed, owners)
        Mapping.new(:email, keyed, key_of: Text.method(:key)) do |draw, key, attempt|
          owner = owners.call(key)
          if owner && attempt < 100
            "#{owner}#{attempt + 1 if attempt.positive?}@#{DOMAIN}"
          else
            "mail#{1000 + draw.int(9_000 * (1 + (attempt / 20)))}@#{DOMAIN}"
          end
        end
      end

      def note(cell, record)
        context.mapping(:email).note(Text.key(cell.original))
        context.needles.add_words(cell.original)
        context.note_email_owner(Text.key(cell.original), record)
      end

      def replace(cell, _record)
        context.mapping(:email)[Text.key(cell.original)]
      end

      def broken?(cell) = !Text.clean(cell.original).match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/)

      # Whether the address is built from the name: "felix.graf@", "fgraf@" or "graf@".
      def self.built_from?(address, name)
        local = address.split("@").first
        [ Text::TRANSLITERATIONS, { "ä" => "a", "ö" => "o", "ü" => "u", "ß" => "ss" } ].any? do |umlauts|
          part = Text.ascii(name, umlauts:).delete("-")
          part.length >= 3 && Text.ascii(local, umlauts:).delete("-").include?(part)
        end
      end
    end
  end
end
