# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "larve"
require "larve/cli"
require "minitest/autorun"
require "stringio"
require "tmpdir"

module RunHelper
  KEY = "a key only for tests"

  def config(columns, **settings)
    Larve::Config.new({ "name" => "test", "columns" => columns }.merge(settings.transform_keys(&:to_s)))
  end

  # Runs files given as { name => text } and returns their outputs.
  def anonymize(files, *configs, **options)
    @run = Larve::Run.new(configs:, key: KEY, **options)
    files.each { |name, text| @run.add(name, text) }
    @run.call.transform_values { |bytes| bytes.dup.force_encoding(Encoding::UTF_8) }
  end

  # The replacements of one column of values.
  def replace(type, *values, **options)
    csv = CSV.generate { |rows| [ "Feld", *values ].each { |value| rows << [ value, "x" ] } }.sub("Feld,x", "Feld,Rest")
    output = anonymize({ "a.csv" => csv }, config({ "Feld" => type, "Rest" => { "type" => "keep", "leak_check" => false } }), **options)
    CSV.parse(output.fetch("a.csv"), headers: true).map { |row| row["Feld"] }
  end

  def table(text, separator: ",") = CSV.parse(text, headers: true, col_sep: separator)
end

Minitest::Test.include(RunHelper)
