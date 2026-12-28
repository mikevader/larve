# frozen_string_literal: true

module Larve
  # Original => replacement for one kind of value, one to one: two different originals never
  # share a replacement, or two people would become one.
  #
  # All originals are noted first and assigned together (#settle), in sorted order, so the
  # result depends neither on the order of files nor of rows, and a replacement can be kept
  # from being another original of the same input.
  class Mapping
    ATTEMPTS = 5_000

    # The block turns (draw, key, attempt) into a candidate. `key_of` says when two candidates,
    # or a candidate and an original, are the same value. An original of the input is avoided
    # as a replacement for the first `avoid_originals` attempts.
    def initialize(name, keyed, key_of:, avoid_originals: ATTEMPTS, &generate)
      @name = name
      @keyed = keyed
      @key_of = key_of
      @avoid_originals = avoid_originals
      @generate = generate
      @originals = Set.new
      @taken = Set.new
      @replacements = {}
    end

    def note(key)
      @originals << key
    end

    def original?(key)
      @originals.include?(key)
    end

    def settle
      @originals.sort.each { |key| assign(key) unless @replacements.key?(key) }
    end

    def [](key)
      @replacements.fetch(key)
    end

    def inspect = "#<Larve::Mapping #{@name}>"

    private

    def assign(key)
      ATTEMPTS.times do |attempt|
        candidate = @generate.call(@keyed.draw(@name, key, attempt), key, attempt)
        candidate_key = @key_of.call(candidate)
        next if candidate_key == key || @taken.include?(candidate_key)
        next if attempt < @avoid_originals && @originals.include?(candidate_key)

        @taken << candidate_key
        return @replacements[key] = candidate
      end
      raise Error, "ran out of replacements for #{@name.to_s.tr("_", " ")} values"
    end
  end
end
