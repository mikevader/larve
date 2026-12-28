# frozen_string_literal: true

require_relative "test_helper"

class ConfigTest < Minitest::Test
  def refused(settings)
    assert_raises(Larve::Error) { Larve::Config.new(settings) }.message
  end

  def test_mistakes_are_named
    assert_includes refused({}), "columns"
    assert_includes refused({ "columns" => { "A" => "keep" }, "colour" => 1 }), "colour"
    assert_includes refused({ "columns" => { "A" => "undecided", "B" => nil } }), "A, B"
    assert_includes refused({ "columns" => { "A" => "adress" } }), "adress"
    assert_includes refused({ "columns" => { "A" => { "type" => "keep", "order" => "x" } } }), "order"
    assert_includes refused({ "columns" => { "A" => { "type" => "full_name", "order" => "x" } } }), "first_last"
    assert_includes refused({ "columns" => { "A" => "keep" }, "header_row" => 0 }), "header_row"
  end

  def test_every_bundled_config_is_valid_and_fits_its_own_columns
    bundled = Larve::ConfigSet.bundled

    refute_empty bundled
    bundled.each do |config|
      rows = Array.new(config.header_row - 1) { [] } + [ config.fields ]
      assert_equal config.name, Larve::ConfigSet.new.fit(Larve::Formats::Table.new("x", rows)).name
    end
  end

  def test_an_own_config_comes_before_a_bundled_one
    fields = Larve::ConfigSet.bundled.first.fields
    header = Array.new(Larve::ConfigSet.bundled.first.header_row - 1) { [] } + [ fields ]
    own = config(fields.to_h { |field| [ field, "blank" ] }, header_row: header.size)

    assert_same own, Larve::ConfigSet.new([ own ]).fit(Larve::Formats::Table.new("x", header))
  end

  def test_a_draft_guesses_what_it_can_and_leaves_the_rest_undecided
    part = Larve::Formats::Table.new("x", [ %w[Nachname Geburtsdatum E-Mail Lieblingsfarbe], [ "Roth", "1.1.1990", "a@b.ch", "rot" ] ])
    draft = YAML.safe_load(Larve::Draft.call(part, name: "x"))

    assert_equal %w[last_name date_of_birth email undecided], draft["columns"].values
    refute_includes Larve::Draft.call(part, name: "x"), "Roth"
    assert_includes refused(draft), "Lieblingsfarbe"
  end
end
