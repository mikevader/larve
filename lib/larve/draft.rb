# frozen_string_literal: true

module Larve
  # A first config for a file, from its column names alone. What they don't settle is left
  # undecided, and a run refuses the config until somebody has decided.
  module Draft
    GUESSES = [
      [ /\A(e ?mail|mail)( ?adresse| address)?\z/, "email" ],
      [ /\A(vorname|first ?name|given ?name|prénom|prenom|nome)\z/, "first_name" ],
      [ /\A(nachname|name|familienname|last ?name|family ?name|surname|nom|cognome)\z/, "last_name" ],
      [ /\A(kunde|klient|full ?name|(customer|client) name)\z/, "full_name" ],
      [ /\A(geburtsdatum|geb\.? ?datum|geboren|date of birth|birth ?date|birthday|date de naissance)\z/, "date_of_birth" ],
      [ /\A(telefon|telefonnummer|tel\.?|mobile?|natel|handy|phone|téléphone|phone number|telefon ?nummer mobile)\z/, "phone" ],
      [ /\A(strasse|straße|street|rue|via|adresse)\z/, "street" ],
      [ /\A(hausnummer|haus ?nr\.?|house ?number)\z/, "house_number" ],
      [ /\A(plz|postleitzahl|zip|zip ?code|postal ?code|npa)\z/, "zip" ],
      [ /\A(ort|ortschaft|stadt|city|town|localité|lieu)\z/, "city" ],
      [ /\A(kanton|canton)\z/, "canton" ],
      [ /\A(land|country|pays)\z/, "country" ],
      [ /\A(ahv|ahv ?nummer|ahv ?nr\.?|ahvn13|avs|numéro avs)\z/, "ahv" ],
      [ /\A(gln|ean)( ?nummer| ?nr\.?)?\z/, "gln" ],
      [ /\A(iban|qr iban)\z/, "iban" ],
      [ /\A((rechnungs|kunden) ?(nummer|nr\.?|id)|(invoice|customer) (number|id)|id|uuid)\z/, "number" ],
      [ /\A(datum|(rechnungs|zahlungs) ?datum|fällig am|(issue|due|invoice|payment) date|(created|updated) at)\z/, "date" ],
      [ /\A(betrag|total|summe|preis|offen|bezahlt|amount|price|montant)\z/, "amount" ],
      [ /\A(bemerkung(en)?|notiz(en)?|kommentar|beschreibung|remarks?|notes?|comments?|description|remarque)\z/, "blank" ],
      [ /\A(geschlecht|anrede|sprache|gender|sex|language|status|währung|currency)\z/, "keep" ]
    ].freeze

    module_function

    def call(part, name:, header_row: 1)
      layout = Struct.new(:header_row, :preamble).new(header_row, "blank")
      fields = part.fields(layout)
      raise Error, "#{part.label}: row #{header_row} holds no column names" if fields.empty?

      settings = { "name" => name }
      settings["header_row"] = header_row unless header_row == 1
      settings["columns"] = fields.to_h { |field| [ field, guess(field) ] }
      "# Drafted by larve from the column names. Replace every \"undecided\"; `larve types` lists\n" \
        "# what a column can be. Check the others too: a name can mislead.\n" + settings.to_yaml.delete_prefix("---\n")
    end

    def guess(field)
      name = field.split(".").last.delete("[]").gsub(/([a-z])([A-Z])/, "\\1 \\2").tr("_-", " ").strip.downcase
      GUESSES.find { |pattern, _| pattern.match?(name) }&.last || Config::UNDECIDED
    end
    private_class_method :guess
  end
end
