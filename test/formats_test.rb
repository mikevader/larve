# frozen_string_literal: true

require_relative "test_helper"

class FormatsTest < Minitest::Test
  KEEP = { "A" => "keep", "B" => "keep" }.freeze

  def test_csv_is_written_the_way_it_was_read
    [
      "A,B\n1,2\n", "A;B\r\n1;2\r\n", "A\tB\n1\t2", "\"A\",\"B\"\n\"1\",\"2\"\n", "\uFEFFA;B\nä;ö\n", "A,B\n\"a,b\",\"x\ny\"\n", "A,B\n,\n"
    ].each { |text| assert_equal text, anonymize({ "a.csv" => text }, config(KEEP))["a.csv"] }
  end

  def test_windows_1252_stays_windows_1252
    bytes = "A;B\nMüller;Zoë\n".encode("Windows-1252").b

    assert_equal bytes, anonymize({ "a.csv" => bytes }, config(KEEP))["a.csv"].b
  end

  def test_broken_files_are_refused_without_quoting_them
    { "a.csv" => "A,B\n\"Roth,1\n", "a.json" => "{\"name\": Roth}", "a.xlsx" => "Roth" }.each do |name, text|
      error = assert_raises(Larve::Error, name) { anonymize({ name => text }, config(KEEP)) }
      refute_includes error.message, "Roth"
    end
  end

  def test_rows_above_the_header_go_unless_kept
    text = "Firma Roth,\nA,B\n1,2\n"

    refute_includes anonymize({ "a.csv" => text }, config(KEEP, header_row: 2))["a.csv"], "Roth"
    assert_equal text, anonymize({ "a.csv" => text }, config(KEEP, header_row: 2, preamble: "keep"))["a.csv"]
  end

  def test_json_keeps_structure_and_types_and_reaches_nested_values
    document = { "customers" => [
      { "id" => 7, "first" => "Eva", "last" => "Roth", "active" => true, "note" => nil, "tags" => [ "a", "b" ],
        "contact" => { "email" => "eva.roth@gmx.ch", "address" => { "street" => "Dorfweg 3", "zip" => 6370, "city" => "Stans" } } }
    ] }
    rules = { "customers[].id" => "number", "customers[].first" => "first_name", "customers[].last" => "last_name", "customers[].active" => "keep",
              "customers[].note" => "blank", "customers[].tags[]" => "keep", "customers[].contact.email" => "email",
              "customers[].contact.address.street" => "street", "customers[].contact.address.zip" => "zip", "customers[].contact.address.city" => "city" }
    customer = JSON.parse(anonymize({ "a.json" => JSON.generate(document) }, config(rules))["a.json"]).fetch("customers").first

    assert_kind_of Integer, customer["id"]
    assert_equal [ true, nil, %w[a b] ], customer.values_at("active", "note", "tags")
    assert_equal "#{Larve::Types::Text.ascii(customer["first"])}.#{Larve::Types::Text.ascii(customer["last"])}@example.com", customer["contact"]["email"]
    address = customer["contact"]["address"]
    assert(Larve::Data.places.any? { |place| place.zip == address["zip"].to_s && place.city == address["city"] })
  end

  def test_a_new_json_value_stops_the_run
    error = assert_raises(Larve::Error) { anonymize({ "a.json" => '[{"a":1,"b":2,"c":{"d":3}}]' }, config({ "[].a" => "keep", "[].b" => "keep" })) }

    assert_includes error.message, "[].c.d"
  end

  def workbook
    book = RubyXL::Workbook.new
    book.creator = "Eva Roth"
    sheet = book[0]
    sheet.sheet_name = "Kunden"
    [ "Nachname", "Geboren", "PLZ", "Aktiv" ].each_with_index { |text, column| sheet.add_cell(0, column, text) }
    sheet.add_cell(1, 0, "Roth")
    sheet.add_cell(1, 1, DateTime.new(1994, 6, 21)).set_number_format("dd.mm.yyyy")
    sheet.add_cell(1, 2, "0123")
    sheet.add_cell(1, 3, true)
    book
  end

  XLSX_RULES = { "Nachname" => "last_name", "Geboren" => "date_of_birth", "PLZ" => "keep", "Aktiv" => "keep" }.freeze

  def test_xlsx_keeps_cell_types_and_number_formats
    bytes = anonymize({ "a.xlsx" => workbook.stream.string }, config(XLSX_RULES))["a.xlsx"].b
    row = RubyXL::Parser.parse_buffer(bytes)["Kunden"][1]

    refute_equal "Roth", row[0].value
    assert_kind_of DateTime, row[1].value
    assert_equal "dd.mm.yyyy", row[1].number_format.format_code
    assert_equal "0123", row[2].value
    assert_equal RubyXL::DataType::BOOLEAN, row[3].datatype
  end

  def test_nothing_of_the_original_workbook_remains_in_any_of_its_parts
    bytes = anonymize({ "a.xlsx" => workbook.stream.string }, config(XLSX_RULES))["a.xlsx"].b

    Zip::File.open_buffer(StringIO.new(bytes)) do |zip|
      zip.entries.each { |entry| refute_includes entry.get_input_stream.read.to_s.b, "Roth", entry.name }
    end
  end

  def test_every_sheet_needs_a_config
    book = workbook
    book.add_worksheet("Intern").add_cell(0, 0, "Frau Roth")
    error = assert_raises(Larve::Error) { anonymize({ "a.xlsx" => book.stream.string }, config(XLSX_RULES)) }

    assert_includes error.message, "Intern"
    refute_includes error.message, "Roth"
  end
end
