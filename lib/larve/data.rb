# frozen_string_literal: true

module Larve
  # The bundled lists: places, streets, names and cantons.
  module Data
    ROOT = File.expand_path("../../data", __dir__)
    Place = Struct.new(:zip, :city, :canton, :language)

    module_function

    def places
      @places ||= File.readlines(File.join(ROOT, "places.csv"), chomp: true, encoding: "UTF-8")
                      .drop(1).map { |line| Place.new(*line.split(",")).freeze }.freeze
    end

    def places_by_zip
      @places_by_zip ||= places.group_by(&:zip).freeze
    end

    def places_by_city
      @places_by_city ||= places.group_by { |place| place.city.downcase }.freeze
    end

    def places_by_language
      @places_by_language ||= places.group_by(&:language).freeze
    end

    def places_by_canton
      @places_by_canton ||= places.group_by(&:canton).freeze
    end

    def streets
      @streets ||= load("streets.yml")
    end

    def last_names
      @last_names ||= File.readlines(File.join(ROOT, "last_names.txt"), chomp: true, encoding: "UTF-8").freeze
    end

    def first_names
      @first_names ||= load("first_names.yml")
    end

    def gender_of(first_name)
      @genders ||= first_names.flat_map { |gender, names| names.map { |name| [ name.downcase, gender ] } }.to_h
      @genders[first_name] || @genders[first_name.split(/[\s-]/).first] || "neutral"
    end

    # Code => [German, French, Italian name]
    def cantons
      @cantons ||= load("cantons.yml")
    end

    def canton_code(text)
      @canton_codes ||= cantons.flat_map { |code, names| [ code, *names ].map { |name| [ name.downcase, code ] } }.to_h
      @canton_codes[text.to_s.strip.downcase]
    end

    def load(file)
      YAML.safe_load_file(File.join(ROOT, file)).freeze
    end
    private_class_method :load
  end
end
