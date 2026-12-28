# frozen_string_literal: true

require_relative "test_helper"

class TypesTest < Minitest::Test
  Swiss = Larve::Types::Swiss

  def test_swiss_check_digits_against_published_examples
    assert Swiss.ean13?("7569217076985") # the example number of the AHV's leaflet
    refute Swiss.ean13?("7569217076984")
    assert Swiss.iban?("CH9300762011623852957") # the IBAN registry's example
    refute Swiss.iban?("CH9300762011623852958")
  end

  def test_ahv_numbers_are_valid_and_keep_their_formatting
    dotted, plain, broken = replace("ahv", "756.9217.0769.85", "7569217076985", "756.1111.1111.11")

    assert_match(/\A756\.\d{4}\.\d{4}\.\d{2}\z/, dotted)
    assert Swiss.ean13?(dotted.delete("."))
    assert_equal dotted.delete("."), plain
    assert Swiss.ean13?(broken.delete("."))
    refute_equal dotted, broken
    assert_equal({ "Feld" => 1 }, @run.report.parts.first.broken)
  end

  def test_glns_are_valid
    gln, = replace("gln", "7601000000019")

    assert_match(/\A7601\d{9}\z/, gln)
    assert Swiss.ean13?(gln)
  end

  def test_ibans_are_valid_and_a_qr_iban_stays_one
    spaced, plain, qr, foreign = replace("iban", "CH93 0076 2011 6238 5295 7", "CH9300762011623852957", "CH4431999123000889012", "DE89370400440532013000")

    assert_match(/\ACH\d{2}( \d{4}){4} \d\z/, spaced)
    assert_equal spaced.delete(" "), plain
    assert_includes 30_000..31_999, qr[4, 5].to_i
    [ plain, qr, foreign ].each { |iban| assert Swiss.iban?(iban), iban }
  end

  def test_phones_keep_kind_and_formatting_and_are_recognised_however_written
    mobile, same, zeros, landline, foreign, junk = replace("phone", "+41 79 555 77 88", "079/555 77 88", "0041 (0)79 555 77 88", "044 555 12 34", "+49 170 1234567", "n/a")

    assert_match(/\A\+41 7[5-9] \d{3} \d{2} \d{2}\z/, mobile)
    assert_match(%r{\A07[5-9]/\d{3} \d{2} \d{2}\z}, same)
    assert_match(/\A0041 \(0\)7[5-9] \d{3} \d{2} \d{2}\z/, zeros)
    assert_equal 1, [ mobile, same, zeros ].map { |phone| phone.delete("^0-9")[-9..] }.uniq.size
    assert_match(/\A0[2-9]\d \d{3} \d{2} \d{2}\z/, landline)
    refute_match(/\A07/, landline)
    [ foreign, junk ].each { |phone| assert_match(/\A\+41 7[5-9] \d{3} \d{2} \d{2}\z/, phone) }
  end

  def test_names_are_never_another_original_and_never_shared
    originals = Larve::Data.last_names.first(300)
    replacements = replace("last_name", *originals)

    assert_equal originals.size, replacements.uniq.size
    assert_empty replacements & originals
  end

  def test_more_names_than_the_list_holds_still_get_one_each
    originals = Larve::Data.last_names + ("aaa".."zzz").first(500).map { |letters| "Familie#{letters}" }
    replacements = replace("last_name", *originals)

    assert_equal originals.size, replacements.uniq.size
    assert_empty replacements & originals
    assert_operator replacements.count { |name| name.include?("-") }, :<, originals.size / 10
  end

  def test_case_and_spacing_do_not_make_another_name
    plain, upper, spaced = replace("last_name", "Müller", "MÜLLER", " müller ")

    assert_equal plain.upcase, upper
    assert_equal plain.downcase, spaced
  end

  def test_first_names_keep_their_gender
    names = Larve::Data.first_names

    assert_includes names["female"], replace("first_name", "Verena").first
    assert_includes names["male"], replace("first_name", "Hansruedi").first
    assert_includes names["neutral"], replace("first_name", "Xqzt").first
  end

  def test_full_names_are_split_and_joined_in_their_order
    csv = "Vorname,Nachname,Voll,Umgekehrt\nAnna Maria,von Allmen,Anna Maria von Allmen,von Allmen Anna Maria\n,,\"von Allmen, Anna Maria\",\n"
    rules = { "Vorname" => "first_name", "Nachname" => "last_name", "Voll" => "full_name", "Umgekehrt" => { "type" => "full_name", "order" => "last_first" } }
    row, comma = table(anonymize({ "a.csv" => csv }, config(rules)).fetch("a.csv")).to_a.drop(1)

    assert_equal "#{row[0]} #{row[1]}", row[2]
    assert_equal "#{row[1]} #{row[0]}", row[3]
    assert_equal "#{row[1]}, #{row[0]}", comma[2]
  end

  def test_emails_follow_the_name_and_cannot_be_delivered
    csv = "Vorname,Nachname,E-Mail\nJürg,Müller,juerg.mueller@bluewin.ch\nEva,Roth,info@example.org\n"
    first, second = table(anonymize({ "a.csv" => csv }, config({ "Vorname" => "first_name", "Nachname" => "last_name", "E-Mail" => "email" })).fetch("a.csv")).to_a.drop(1)

    assert_equal "#{Larve::Types::Text.ascii(first[0])}.#{Larve::Types::Text.ascii(first[1])}@example.com", first[2]
    assert_match(/\Amail\d+@example\.com\z/, second[2])
  end

  def test_numbers_keep_their_shape_year_and_prefix
    invoice, customer, integer, uuid = replace({ "type" => "number", "prefix" => "KD-" }, "2026-0004", "KD-A17", "4711", "3f2504e0-4f89-41d3-9a0c-0305e82c3301")

    assert_match(/\A2026-\d{4}\z/, invoice)
    assert_match(/\AKD-[A-Z][1-9]\d\z/, customer)
    assert_match(/\A[1-9]\d{3}\z/, integer)
    assert_match(/\A\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z/, uuid)
  end

  def test_short_numbers_stay_distinct_even_when_every_one_is_taken
    originals = (1..150).map(&:to_s)
    replacements = replace("number", *originals)

    assert_equal 150, replacements.uniq.size
    originals.zip(replacements) { |original, replacement| refute_equal original, replacement }
  end

  def test_business_dates_move_together_by_whole_weeks_in_every_form
    values = [ "01.11.2026", "2026-11-01", "2026-11-01T10:30:00Z", "1.11.26", "20261101", "11/27/2026" ]
    dates = replace("date", *values)

    moved = Date.strptime(dates[0], "%d.%m.%Y")
    days = (Date.new(2026, 11, 1) - moved).to_i
    assert_equal 0, days % 7
    assert_includes 28..364, days
    assert_equal moved.iso8601, dates[1]
    assert_equal "#{moved.iso8601}T10:30:00Z", dates[2]
    assert_equal moved.strftime("%-d.%-m.%y"), dates[3].sub(/\A0/, "")
    assert_equal moved.strftime("%Y%m%d"), dates[4]
    assert_equal Date.new(2026, 11, 27) - days, Date.strptime(dates[5], "%m/%d/%Y")
  end

  def test_birth_dates_keep_the_age_roughly
    date, same, broken = replace("date_of_birth", "21.06.1994", "1994-06-21", "unbekannt")

    moved = Date.strptime(date, "%d.%m.%Y")
    assert_includes 30..180, (moved - Date.new(1994, 6, 21)).abs.to_i
    assert_equal moved.iso8601, same
    assert_match(/\A\d\d\.\d\d\.\d{4}\z/, broken)
  end

  def test_a_newborn_is_not_born_in_the_future
    Array.new(20) { |days| (Date.today - days).iso8601 }.then { |dates| replace("date_of_birth", *dates) }
         .each { |date| assert_operator Date.iso8601(date), :<=, Date.today }
  end

  def test_amounts_stay_or_scale_and_text_among_them_goes
    values = [ "1'250.00", "CHF 99.90", "12,50", "1250", "siehe Frau Roth" ]

    assert_equal values.first(4) + [ "" ], replace("amount", *values)
    assert_equal [ "625.00", "CHF 49.95", "6,25", "625", "" ], replace("amount", *values, scale_amounts: 0.5)
    assert_equal [ "2'500.00" ], replace("amount", "1'250.00", scale_amounts: 2.0)
  end

  def test_free_text_is_blanked_or_filled
    assert_equal [ "" ], replace("blank", "Tochter von Frau Roth")
    filler, = replace("filler", "Tochter von Frau Roth, kommt immer am Montag")
    refute_includes filler, "Roth"
    assert_operator filler.length, :>=, 40
  end

  def test_blank_stays_blank
    types = Larve::Types::ALL.keys - %w[keep]
    types.each { |type| assert_equal [ nil ], replace(type, nil), type }
  end
end
