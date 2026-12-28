# frozen_string_literal: true

module Larve
  # What each column of one kind of export holds, read from a YAML file:
  #
  #   name: customers
  #   header_row: 1          # default 1; tables only
  #   preamble: blank        # rows above the header: blank (default) or keep
  #   columns:
  #     Nachname: last_name
  #     Status: keep
  #     Kunde: { type: full_name, order: last_first }
  class Config
    KEYS = %w[name description header_row preamble columns].freeze
    PREAMBLES = %w[blank keep].freeze
    UNDECIDED = "undecided"

    Rule = Struct.new(:type, :options)

    attr_reader :name, :header_row, :preamble, :rules

    def self.load(path)
      new(YAML.safe_load_file(path), source: File.basename(path))
    rescue Errno::ENOENT
      raise Error, "there is no config file #{path}"
    rescue Psych::Exception
      raise Error, "#{File.basename(path)} is not valid YAML"
    end

    def initialize(settings, source: "the config")
      @source = source
      invalid("needs a list of columns") unless settings.is_a?(Hash) && settings["columns"].is_a?(Hash) && settings["columns"].any?
      unknown = settings.keys - KEYS
      invalid("has unknown settings: #{unknown.join(", ")}") if unknown.any?

      @name = settings.fetch("name") { File.basename(source, ".*") }.to_s
      @header_row = settings.fetch("header_row", 1)
      @preamble = settings.fetch("preamble", "blank")
      invalid("needs a header_row of 1 or more") unless header_row.is_a?(Integer) && header_row.positive?
      invalid("needs a preamble of #{PREAMBLES.join(" or ")}") unless PREAMBLES.include?(preamble)
      @rules = read_rules(settings["columns"])
    end

    def rule(field) = rules[field]
    def fields = rules.keys

    private

    def read_rules(columns)
      undecided = columns.select { |_, rule| rule.nil? || rule == UNDECIDED }.keys
      invalid("has undecided columns: #{undecided.join(", ")}") if undecided.any?

      columns.to_h { |field, rule| [ field.to_s, read_rule(field, rule) ] }
    end

    def read_rule(field, rule)
      rule = { "type" => rule } if rule.is_a?(String)
      invalid("#{field}: a rule is a type, or a type with options") unless rule.is_a?(Hash)

      type = Types::ALL[rule["type"]] or invalid("#{field}: unknown type #{rule["type"].inspect}; see `larve types`")
      options = rule.except("type")
      unknown = options.keys - type.options
      invalid("#{field}: #{rule["type"]} has no option #{unknown.join(", ")}") if unknown.any?
      begin
        type.check_options(options)
      rescue Error => e
        invalid("#{field}: #{e.message}")
      end
      Rule.new(rule["type"], options.freeze).freeze
    end

    def invalid(message)
      raise Error, "#{@source} #{message}"
    end
  end
end
