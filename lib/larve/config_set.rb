# frozen_string_literal: true

module Larve
  # Finds the config that fits a sheet or file: the one most of whose columns are there. The
  # caller's own come before the bundled ones.
  class ConfigSet
    BUNDLED = File.expand_path("../../configs", __dir__)

    def self.bundled
      Dir[File.join(BUNDLED, "*.yml")].sort.map { |path| Config.load(path) }
    end

    def initialize(own = [])
      @own = own
    end

    # A column that isn't in the config is named only here, once at least half of the config's
    # own columns are found: in a file without a header row the "columns" would be somebody's data.
    def fit(part)
      config = best(@own, part) || best(self.class.bundled, part)
      raise Error, "#{part.label}: no config fits its columns; draft one with `larve init`" unless config

      unknown = part.fields(config) - config.fields
      return config if unknown.empty?

      raise Error, "#{part.label}: #{config.name} has no rule for #{unknown.map(&:inspect).join(", ")}"
    end

    private

    def best(configs, part)
      configs.map { |config| [ config, (config.fields & part.fields(config)).size ] }
             .select { |config, found| found.positive? && found * 2 >= config.fields.size }
             .max_by(&:last)&.first
    end
  end
end
