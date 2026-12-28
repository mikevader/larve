# frozen_string_literal: true

require_relative "test_helper"

class RunTest < Minitest::Test
  CUSTOMERS = "Nr;Vorname;Nachname;Telefon\n12;Eva;Roth;079 555 11 22\n13;Beat;Roth;079 555 11 22\n14;Eva;Muster;\n"
  INVOICES = "Rechnung;Kunde;Name;Status\n2026-0001;12;Eva Roth;PAID\n2026-0002;14;Eva Muster;SENT\n"
  CONFIGS = [
    { "Nr" => "number", "Vorname" => "first_name", "Nachname" => "last_name", "Telefon" => "phone" },
    { "Rechnung" => "number", "Kunde" => "number", "Name" => "full_name", "Status" => "keep" }
  ].freeze

  def configs = CONFIGS.map { |columns| config(columns) }

  def test_equal_values_stay_equal_and_files_still_join
    output = anonymize({ "customers.csv" => CUSTOMERS, "invoices.csv" => INVOICES }, *configs)
    eva, beat, other = table(output["customers.csv"], separator: ";").map(&:to_h)
    first, second = table(output["invoices.csv"], separator: ";").map(&:to_h)

    assert_equal eva["Nachname"], beat["Nachname"]
    assert_equal eva["Vorname"], other["Vorname"]
    assert_equal eva["Telefon"], beat["Telefon"]
    refute_equal eva["Nachname"], other["Nachname"]
    assert_equal [ eva["Nr"], "#{eva["Vorname"]} #{eva["Nachname"]}" ], first.values_at("Kunde", "Name")
    assert_equal [ other["Nr"], "#{other["Vorname"]} #{other["Nachname"]}" ], second.values_at("Kunde", "Name")
    assert_equal %w[PAID SENT], [ first, second ].map { |row| row["Status"] }
  end

  def test_the_order_of_files_does_not_matter_with_a_key
    files = { "customers.csv" => CUSTOMERS, "invoices.csv" => INVOICES }

    assert_equal anonymize(files, *configs), anonymize(files.to_a.reverse.to_h, *configs)
  end

  def test_without_a_key_every_run_differs
    outputs = Array.new(2) do
      run = Larve::Run.new(configs:)
      run.add("customers.csv", CUSTOMERS)
      run.call
    end

    refute_equal(*outputs)
  end

  def test_a_short_key_is_refused
    assert_raises(Larve::Error) { Larve::Run.new(key: "short") }
  end

  def test_an_unknown_column_stops_the_run_and_is_named
    error = assert_raises(Larve::Error) { anonymize({ "a.csv" => CUSTOMERS.sub("Telefon", "Telefon;Hobby") }, *configs) }

    assert_includes error.message, "Hobby"
  end

  def test_a_file_without_a_header_never_has_its_data_named
    error = assert_raises(Larve::Error) { anonymize({ "a.csv" => CUSTOMERS.lines.drop(1).join }, *configs) }

    refute_match(/Eva|Roth|079/, error.message)
  end

  def test_a_value_beyond_the_header_stops_the_run
    error = assert_raises(Larve::Error) { anonymize({ "a.csv" => CUSTOMERS.sub("11 22\n", "11 22;Frau Roth\n") }, *configs) }

    assert_includes error.message, "column 5 (no header)"
    refute_includes error.message, "Frau"
  end

  def test_an_original_in_a_kept_column_is_a_leak
    error = assert_raises(Larve::Error) { anonymize({ "i.csv" => INVOICES.sub("SENT", "an Frau Roth") }, *configs) }

    assert_includes error.message, "row 3, Status"
    refute_includes error.message, "Roth"
  end

  def test_a_phone_number_in_a_kept_column_is_found_in_other_formatting
    assert_raises(Larve::Error) { anonymize({ "p.csv" => CUSTOMERS, "i.csv" => INVOICES.sub("SENT", "Tel +41795551122") }, *configs) }
  end

  def test_the_leak_check_can_be_turned_off_for_a_column
    rules = CONFIGS.last.merge("Status" => { "type" => "keep", "leak_check" => false })

    assert_includes anonymize({ "i.csv" => INVOICES.sub("SENT", "Roth") }, config(rules))["i.csv"], "Roth"
  end

  def test_a_short_original_in_a_kept_column_is_only_a_warning
    anonymize({ "p.csv" => "Nachname,Status\nIm,im Haus\nRoth,aktiv\n" }, config({ "Nachname" => "last_name", "Status" => "keep" }))

    assert_equal({ "Status" => 1 }, @run.report.parts.first.chance)
  end

  def test_a_name_in_the_file_name_is_a_leak
    error = assert_raises(Larve::Error) { anonymize({ "export-roth.csv" => CUSTOMERS }, *configs) }

    assert_includes error.message, "rename"
  end

  def test_the_report_holds_no_values
    anonymize({ "customers.csv" => CUSTOMERS, "invoices.csv" => INVOICES }, *configs)

    refute_match(/Eva|Roth|Muster|079|2026/, @run.report.to_s)
    assert_includes @run.report.to_s, "Telefon 2"
  end
end
