# frozen_string_literal: true

require_relative "types/text"
require_relative "types/swiss"
require_relative "types/base"
require_relative "types/plain"
require_relative "types/names"
require_relative "types/email"
require_relative "types/phone"
require_relative "types/numbers"
require_relative "types/dates"
require_relative "types/amount"
require_relative "types/address"

module Larve
  # What a column can hold, and how a value of it is replaced.
  module Types
    ALL = {
      "keep" => Keep, "blank" => Blank, "filler" => Filler,
      "first_name" => FirstName, "last_name" => LastName, "full_name" => FullName,
      "organization" => Organization, "email" => Email, "phone" => Phone,
      "street" => AddressPart, "house_number" => AddressPart, "zip" => AddressPart, "city" => AddressPart,
      "canton" => AddressPart, "country" => AddressPart, "address" => AddressLine,
      "ahv" => Ahv, "gln" => Gln, "iban" => Iban, "number" => Number,
      "date" => BusinessDate, "date_of_birth" => DateOfBirth, "amount" => Amount
    }.freeze
  end
end
