# frozen_string_literal: true

module Larve
  # Anonymizes a set of files together. Everything happens in memory: the outputs are returned
  # once all of them are finished and checked, so a failure leaves nothing half done.
  #
  #   run = Larve::Run.new(configs: [ Larve::Config.load("customers.yml") ])
  #   run.add("customers.csv", bytes)
  #   run.add("invoices.csv", bytes)
  #   run.call      # => { "customers.csv" => bytes, "invoices.csv" => bytes }
  #   run.report
  class Run
    Entry = Struct.new(:name, :format, :document, :parts)

    attr_reader :report

    def initialize(configs: [], key: nil, scale_amounts: nil, address_scope: "region")
      @configs = ConfigSet.new(configs)
      @context = Context.new(key:, scale_amounts:, address_scope:)
      @entries = []
    end

    def add(name, bytes, format: Formats.for(name))
      raise Error, "#{name}: only #{Formats::ALL.keys.join(", ")} files can be read" unless format
      raise Error, "two files are called #{name}" if @entries.any? { |entry| entry.name == name }

      document = Formats.read(format, bytes, name)
      parts = document.parts.map do |part|
        config = @configs.fit(part)
        [ part, config, part.records(config) ]
      end
      @entries << Entry.new(name, format, document, parts)
    end

    def call
      each_filled_cell { |cell, record| type(cell).note(cell, record) }
      @context.settle
      broken = count_broken
      each_filled_cell { |cell, record| cell.value = type(cell).replace(cell, record) }

      reports = []
      outputs = @entries.to_h do |entry|
        entry.parts.each { |part, config, _| part.prepare(config) }
        bytes = entry.document.dump
        chance = check(entry, bytes)
        entry.parts.each { |part, config, records| reports << summary(part, config, records, broken, chance) }
        [ entry.name, bytes ]
      end
      @report = Report.new(reports)
      outputs
    end

    def inspect = "#<Larve::Run #{@entries.size} files>"

    private

    def type(cell) = @context.type(cell.rule.type)

    # Values are read from the originals throughout, so the order of replacing doesn't matter.
    def each_filled_cell
      @entries.each do |entry|
        entry.parts.each do |_, _, records|
          records.each { |record| record.cells.each { |cell| yield cell, record unless cell.blank? } }
        end
      end
    end

    # The output is read again from its bytes, so what is checked is what is written.
    def check(entry, bytes)
      parts = Formats.read(entry.format, bytes, entry.name).parts
      raise Error, "#{entry.name}: the output has other parts than the input" unless parts.size == entry.parts.size

      after = parts.zip(entry.parts).map { |part, (_, config, _)| [ part, config, part.records(config) ] }
      LeakCheck.call(entry.name, entry.parts, after, @context)
    end

    def count_broken
      Hash.new { |hash, records| hash[records] = Hash.new(0) }.compare_by_identity.tap do |broken|
        @entries.flat_map(&:parts).each do |_, _, records|
          records.each { |record| record.cells.each { |cell| broken[records][cell.field] += 1 if !cell.blank? && type(cell).broken?(cell) } }
        end
      end
    end

    def summary(part, config, records, broken, chance)
      cells = records.flat_map(&:cells)
      kept, replaced = cells.partition { |cell| cell.rule.type == "keep" }
      Report::Part.new(part.label, config.name, records.size, replaced.reject(&:blank?).map(&:field).tally,
                       kept.map(&:field).uniq, broken[records], chance.slice(*kept.map(&:field).uniq))
    end
  end
end
