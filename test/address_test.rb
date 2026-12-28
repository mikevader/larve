# frozen_string_literal: true

require_relative "test_helper"

class AddressTest < Minitest::Test
  RULES = { "Strasse" => "street", "PLZ" => "zip", "Ort" => "city", "Kanton" => "canton", "Land" => "country" }.freeze

  def move(*rows, rules: RULES, **options)
    csv = CSV.generate { |out| [ rules.keys, *rows ].each { |row| out << row } }
    table(anonymize({ "a.csv" => csv }, config(rules), **options).fetch("a.csv")).map(&:fields)
  end

  def place(zip, city) = Larve::Data.places.find { |place| place.zip == zip && place.city == city }

  def test_the_parts_fit_together_and_stay_in_the_language_region
    [ [ "Bahnhofstrasse 3", "6370", "Stans", "NW", "CH" ], [ "Rue du Lac 4", "1003", "Lausanne", "VD", "CH" ], [ "Via Nuova 1", "6900", "Lugano", "TI", "CH" ] ].zip(%w[de fr it]).each do |row, language|
      street, zip, city, canton, country = move(row).first
      place = place(zip, city)

      refute_nil place, "#{zip} #{city}"
      assert_equal [ canton, language ], [ place.canton, place.language ]
      assert(Larve::Data.streets[language].any? { |name| street.match?(/\A#{Regexp.escape(name)} \d+\z/) })
      assert_equal "CH", country
    end
  end

  def test_the_canton_scope_keeps_the_canton
    assert_equal "NW", move([ "Bahnhofstrasse 3", "6370", "Stans", "NW", "CH" ], address_scope: "canton").first[3]
  end

  def test_a_household_stays_together_and_neighbours_stay_apart
    first, same, neighbour = move([ "Dorfweg 3", "6370", "Stans", "NW", "CH" ], [ "dorfweg  3", "6370", "Stans", nil, nil ], [ "Dorfweg 5", "6370", "Stans", "NW", "CH" ])

    assert_equal first.first(3).map(&:downcase), same.first(3).map(&:downcase)
    refute_equal first.first(3), neighbour.first(3)
  end

  def test_a_canton_keeps_its_form_and_a_foreign_address_becomes_swiss
    written, foreign = move([ "Dorfweg 3", "4444", "Rümlingen", "Basel-Landschaft", "Schweiz" ], [ "Hauptstr. 5", "79539", "Lörrach", nil, "Deutschland" ])

    assert_equal Larve::Data.cantons.fetch(place(written[1], written[2]).canton).first, written[3]
    refute_nil place(foreign[1], foreign[2])
    assert_equal "Schweiz", foreign[4]
  end

  def test_a_house_number_of_its_own
    street, number, = move([ "Dorfweg", "3", "6370", "Stans" ], rules: { "Strasse" => "street", "Nr" => "house_number", "PLZ" => "zip", "Ort" => "city" }).first

    refute_match(/\d/, street)
    assert_match(/\A\d+\z/, number)
  end

  def test_two_addresses_in_one_record
    rules = { "S1" => { "type" => "street", "group" => "home" }, "Z1" => { "type" => "zip", "group" => "home" }, "O1" => { "type" => "city", "group" => "home" },
              "S2" => { "type" => "street", "group" => "bill" }, "Z2" => { "type" => "zip", "group" => "bill" }, "O2" => { "type" => "city", "group" => "bill" } }
    row = move([ "Dorfweg 3", "6370", "Stans", "Seeweg 9", "8001", "Zürich" ], rules:).first

    refute_nil place(row[1], row[2])
    refute_nil place(row[4], row[5])
    refute_equal row.first(3), row.last(3)
  end

  def test_an_address_in_one_line_matches_the_one_in_columns
    csv = "Strasse,PLZ,Ort,Ganz\nDorfweg 3,6370,Stans,\"Dorfweg 3, 6370 Stans\"\n,,,irgendwo\n"
    row, broken = table(anonymize({ "a.csv" => csv }, config({ "Strasse" => "street", "PLZ" => "zip", "Ort" => "city", "Ganz" => "address" })).fetch("a.csv")).map(&:fields)

    assert_equal "#{row[0]}, #{row[1]} #{row[2]}", row[3]
    assert_match(/\A.+ \d+, \d{4} .+\z/, broken[3])
  end
end
