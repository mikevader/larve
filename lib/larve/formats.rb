# frozen_string_literal: true

require_relative "formats/table"
require_relative "formats/csv"
require_relative "formats/xlsx"
require_relative "formats/json"

module Larve
  # Reading and writing files. A document has #parts, each fitted with its own config and
  # offering #label, #fields(config), #records(config), #loose_texts(config) and #prepare(config);
  # and #dump, its bytes with every change made to the records' cells.
  module Formats
    ALL = { "csv" => Csv, "xlsx" => Xlsx, "json" => Json }.freeze

    module_function

    def for(filename)
      ALL[File.extname(filename).delete_prefix(".").downcase]
    end

    # A parser's own message may quote the file, so it is not passed on.
    def read(format, bytes, name)
      format.new(bytes, name)
    rescue Error
      raise
    rescue StandardError
      raise Error, "#{name} can't be read as #{ALL.key(format).upcase}"
    end
  end
end
