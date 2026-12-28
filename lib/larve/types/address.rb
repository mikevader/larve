# frozen_string_literal: true

module Larve
  module Types
    # An invented address at a real place: postcode, town and canton belong together, the street
    # has a typical name in the place's language.
    Address = Struct.new(:street_name, :house_number, :place) do
      def street = "#{street_name} #{house_number}"
    end

    # Addresses are mapped whole, so a household stays together, and two at the same place don't
    # have to move to the same one.
    module Addresses
      LINE = /\A(?<street>.*?)(?<separator>\s*[,;\n]\s*|\s+)(?:CH-?\s?)?(?<zip>[1-9]\d{3})\s+(?<city>\D.*)\z/m

      module_function

      def mapping(keyed, scope:, cantons:)
        Mapping.new(:address, keyed, key_of: method(:key_of)) do |draw, key, _attempt|
          street, zip, city, = key
          home = original_place(zip, city)
          canton = home&.canton || cantons[key]
          places = scope == "canton" && canton ? Data.places_by_canton.fetch(canton) : Data.places_by_language.fetch(language(home, canton))
          place = pick(places, draw) { |candidate| candidate.zip != zip && Text.key(candidate.city) != city }
          name = pick(Data.streets.fetch(place.language), draw) { |candidate| !street.start_with?(Text.key(candidate)) }
          Address.new(name, 1 + draw.int(60), place)
        end
      end

      # [street with number, postcode, town]; only for an address without any of them, the canton.
      def key(street: nil, house_number: nil, zip: nil, city: nil, canton: nil)
        parts = [ "#{Text.key(street)} #{Text.key(house_number)}".strip, plain_zip(zip), Text.key(city) ]
        parts.all?(&:empty?) ? [ *parts, Text.key(canton) ] : parts
      end

      def plain_zip(zip) = Text.key(zip).sub(/\Ach[- ]?(?=\d)/, "")

      def key_of(address) = [ Text.key(address.street), address.place.zip, Text.key(address.place.city) ]

      def original_place(zip, city)
        places = Data.places_by_zip[zip]
        places&.find { |place| Text.key(place.city) == city } || places&.first || Data.places_by_city[city]&.first
      end

      def language(home, canton)
        return home.language if home
        return "de" unless canton

        Data.places_by_canton.fetch(canton).map(&:language).tally.max_by(&:last).first
      end

      def pick(list, draw)
        20.times { (candidate = draw.pick(list)) && yield(candidate) && (return candidate) }
        draw.pick(list)
      end
      private_class_method :original_place, :language, :pick
    end

    # One column of an address. The columns of a record form one address; a second one in the
    # same record, such as a billing address, needs `group` on its columns.
    class AddressPart < Base
      PARTS = %w[street house_number zip city canton country].freeze

      def self.options = %w[group]

      def note(cell, record)
        parts = parts(cell, record)
        context.note_address(Addresses.key(**parts), Data.canton_code(parts[:canton]))
        context.needles.add_words("#{Text.clean(parts[:street])} #{Text.clean(parts[:house_number])}") if cell.rule.type == "street"
      end

      def replace(cell, record)
        parts = parts(cell, record)
        address = context.mapping(:address)[Addresses.key(**parts)]
        case cell.rule.type
        when "street" then Text.like(cell.original, parts[:house_number] ? address.street_name : address.street)
        when "house_number" then Text.cast(cell.original, address.house_number.to_s)
        when "zip" then Text.cast(cell.original, address.place.zip)
        when "city" then Text.like(cell.original, address.place.city)
        when "canton" then canton(cell.original, address.place.canton)
        when "country" then country(cell.original)
        end
      end

      def must_change?(cell) = %w[street zip city].include?(cell.rule.type)

      def broken?(cell)
        case cell.rule.type
        when "zip" then !Addresses.plain_zip(cell.original).match?(/\A[a-z]{0,2}-?[\da-z ]{4,8}\z/)
        when "canton" then Data.canton_code(cell.original).nil?
        else false
        end
      end

      private

      def parts(cell, record)
        group = cell.rule.options["group"]
        cells = record.cells.select { |other| PARTS.include?(other.rule.type) && other.rule.options["group"] == group && !other.blank? }
        cells.reject { |other| other.rule.type == "country" }.to_h { |other| [ other.rule.type.to_sym, other.original ] }
      end

      # "BL" or "Basel-Landschaft", in the language the original used.
      def canton(original, code)
        text = Text.clean(original)
        return text == text.downcase ? code.downcase : code if text.length <= 2

        languages = Data.cantons.values.find { |names| names.map(&:downcase).include?(text.downcase) }
        Data.cantons.fetch(code)[languages&.index { |name| name.casecmp?(text) } || 0]
      end

      def country(original)
        text = Text.clean(original)
        return "CH" if text.length <= 2
        return "CHE" if text.length == 3
        return original if %w[schweiz suisse svizzera svizra switzerland].include?(text.downcase)

        "Schweiz"
      end
    end

    # A whole address in one value: "Dorfstrasse 12, 8000 Zürich".
    class AddressLine < Base
      def note(cell, _record)
        context.note_address(key(cell), nil)
        context.needles.add_words(line(cell) ? line(cell)[:street] : cell.original)
      end

      def replace(cell, _record)
        address = context.mapping(:address)[key(cell)]
        "#{address.street}#{line(cell) ? line(cell)[:separator] : ", "}#{address.place.zip} #{address.place.city}"
      end

      def broken?(cell) = line(cell).nil?

      private

      def line(cell) = Addresses::LINE.match(cell.original.to_s.strip)

      def key(cell)
        match = line(cell)
        match ? Addresses.key(street: match[:street], zip: match[:zip], city: match[:city]) : Addresses.key(street: cell.original)
      end
    end
  end
end
