# frozen_string_literal: true

module Larve
  # What all types of one run share: the mappings, the secret behind them and the originals the
  # output is searched for.
  class Context
    ADDRESS_SCOPES = %w[region canton].freeze

    attr_reader :needles, :prefixes, :scale_amounts, :shift_days

    def initialize(key: nil, scale_amounts: nil, address_scope: "region")
      raise Error, "the address scope is one of #{ADDRESS_SCOPES.join(", ")}" unless ADDRESS_SCOPES.include?(address_scope)
      raise Error, "amounts are scaled by a number above 0" if scale_amounts && !scale_amounts.positive?

      @keyed = Keyed.new(key)
      @scale_amounts = scale_amounts && BigDecimal(scale_amounts.to_s)
      @shift_days = 7 * @keyed.draw(:shift).between(Types::BusinessDate::WEEKS)
      @needles = LeakCheck::Needles.new
      @prefixes = Set.new
      @full_names = Set.new
      @column_names = { first_name: Set.new, last_name: Set.new }
      @email_records = Hash.new { |records, email| records[email] = [] }
      @email_owners = {}
      @cantons = {}
      @types = {}
      @mappings = build_mappings(address_scope)
    end

    def type(name) = @types[name] ||= Types::ALL.fetch(name).new(self)
    def mapping(name) = @mappings.fetch(name)
    def draw(*scope) = @keyed.draw(*scope)

    def note_name(kind, value)
      @column_names.fetch(kind) << Types::Text.key(value)
      mapping(kind).note(Types::Text.key(value))
      needles.add_words(value)
    end

    def note_full_name(value, order)
      @full_names << [ value, order ]
    end

    def note_email_owner(key, record)
      @email_records[key] << record
    end

    # The smallest canton wins when the same address comes with two, so order doesn't matter.
    def note_address(key, canton)
      mapping(:address).note(key)
      @cantons[key] = [ @cantons[key], canton ].compact.min
    end

    def split_name(value, order)
      Types::Names.split(value, order:, first_names: @column_names[:first_name], last_names: @column_names[:last_name])
    end

    # Fixes every replacement. Full names are split only now, when all name columns are known,
    # and emails follow the names they are built from.
    def settle
      @full_names.each do |value, order|
        first, last = split_name(value, order)
        { first_name: first, last_name: last }.compact.each do |kind, name|
          mapping(kind).note(Types::Text.key(name))
          needles.add_words(name)
        end
      end
      mapping(:first_name).settle
      mapping(:last_name).settle
      @email_records.each { |key, records| @email_owners[key] = email_owner(key, records) }
      @mappings.each_value(&:settle)
    end

    def inspect = "#<Larve::Context>"

    private

    def build_mappings(address_scope)
      {
        first_name: Types::Names.first_name_mapping(@keyed),
        last_name: Types::Names.last_name_mapping(@keyed),
        organization: Types::Organization.mapping(@keyed),
        email: Types::Email.mapping(@keyed, ->(key) { @email_owners[key] }),
        phone: Types::Phone.mapping(@keyed),
        ahv: Types::Ahv.mapping(@keyed),
        gln: Types::Gln.mapping(@keyed),
        iban: Types::Iban.mapping(@keyed),
        number: Types::Number.mapping(@keyed, @prefixes),
        address: Types::Addresses.mapping(@keyed, scope: address_scope, cantons: @cantons)
      }
    end

    # "felix.graf" of the replaced name, when the address was built from the original one.
    def email_owner(key, records)
      names = records.map { |record| name_of(record) }.uniq.select do |name|
        name.compact.any? { |part| Types::Email.built_from?(key, part) }
      end
      first, last = names.min_by { |name| name.map(&:to_s) }
      local = [ first && mapping(:first_name)[Types::Text.key(first)], last && mapping(:last_name)[Types::Text.key(last)] ]
              .compact.map { |part| Types::Text.ascii(part) }.reject(&:empty?).join(".")
      local unless local.empty?
    end

    def name_of(record)
      first = record.find("first_name")&.original
      last = record.find("last_name")&.original
      return [ first, last ] if first || last

      cell = record.find("full_name")
      cell ? split_name(cell.original, Types::FullName.order(cell)) : [ nil, nil ]
    end
  end
end
