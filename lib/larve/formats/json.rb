# frozen_string_literal: true

module Larve
  module Formats
    # A JSON document. A field is the path to a value, with [] for a list's elements:
    # "customers[].address.city". Each object is a record of its own values.
    class Json
      class Tree
        attr_reader :label

        def initialize(label, root)
          @label = label
          @root = [ root ] # in a list of its own, so that a lone value can be replaced too
        end

        def root = @root.first

        def fields(_config) = @fields ||= leaves.map { |leaf| leaf.first }.uniq
        def empty? = leaves.empty?
        def prepare(_config) = nil
        def loose_texts(_config) = []

        def records(config)
          @config = config
          found = []
          walk(@root, 0, "", "", nil) { |record| found << record }
          found
        end

        private

        def leaves
          @leaves ||= [].tap { |found| each_leaf(root, "") { |path| found << [ path ] } }
        end

        def each_leaf(value, path, &)
          case value
          when Hash then value.each { |key, inner| each_leaf(inner, join(path, key), &) }
          when Array then value.each { |inner| each_leaf(inner, "#{path}[]", &) }
          else yield(path.empty? ? "$" : path)
          end
        end

        # `holder[at]` is the value at `path`; `place` is the path with positions, for messages.
        def walk(holder, at, path, place, parent, &)
          value = holder[at]
          case value
          when Hash
            scalars, nested = value.keys.partition { |key| !value[key].is_a?(Hash) && !value[key].is_a?(Array) }
            record = Record.new(scalars.map { |key| cell(value, key, join(path, key), place) }, parent:)
            yield record
            nested.each { |key| walk(value, key, join(path, key), join(place, key), record, &) }
          when Array
            value.each_index { |index| walk(value, index, "#{path}[]", "#{place}[#{index}]", parent, &) }
          else
            yield Record.new([ cell(holder, at, path.empty? ? "$" : path, place) ], parent:)
          end
        end

        def cell(holder, key, path, place)
          Cell.new(field: path, place: place.empty? ? "$" : place, value: holder[key], rule: @config.rule(path)) { |value| holder[key] = value }
        end

        def join(path, key) = path.empty? ? key : "#{path}.#{key}"
      end

      attr_reader :parts

      def initialize(bytes, name)
        text = bytes.dup.force_encoding(Encoding::UTF_8).delete_prefix("\uFEFF")
        @pretty = text.strip.match?(/\A[\[{][^"]*\n/)
        @ends_with_line_end = text.end_with?("\n")
        @tree = Tree.new(name, ::JSON.parse(text, max_nesting: 200))
        @parts = [ @tree ].reject(&:empty?)
      end

      def dump
        text = @pretty ? ::JSON.pretty_generate(@tree.root, max_nesting: 200) : ::JSON.generate(@tree.root, max_nesting: 200)
        @ends_with_line_end ? "#{text}\n" : text
      end
    end
  end
end
