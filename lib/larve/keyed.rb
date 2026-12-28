# frozen_string_literal: true

module Larve
  # Randomness that depends on a secret key and on what it is drawn for: the same key and scope
  # always give the same draws, and without the key they can't be recomputed from the original
  # value, which a plain hash would allow.
  class Keyed
    MIN_KEY_BYTES = 16

    # Without a key of the caller's own, a random one that nothing ever sees.
    def initialize(key = nil)
      raise Error, "the key is too short: at least #{MIN_KEY_BYTES} bytes" if key && key.bytesize < MIN_KEY_BYTES

      @key = key || SecureRandom.bytes(32)
    end

    def draw(*scope)
      Draw.new(@key, JSON.generate(scope))
    end

    def inspect = "#<Larve::Keyed>"

    # A stream of draws for one scope.
    class Draw
      def initialize(key, scope)
        @key = key
        @scope = scope
        @count = 0
        @numbers = []
      end

      # An integer from 0 to limit - 1.
      def int(limit)
        if @numbers.empty?
          @count += 1
          @numbers = OpenSSL::HMAC.digest("SHA256", @key, "#{@count}:#{@scope}").unpack("Q>4")
        end
        @numbers.shift % limit
      end

      def between(range) = range.begin + int(range.size)
      def pick(list) = list[int(list.size)]

      def digits(count)
        return "" if count.zero?
        return digits(12) + digits(count - 12) if count > 12

        int(10**count).to_s.rjust(count, "0")
      end

      def inspect = "#<Larve::Keyed::Draw>"
    end
  end
end
