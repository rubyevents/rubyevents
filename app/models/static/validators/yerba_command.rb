# frozen_string_literal: true

module Static
  module Validators
    # Builds the `yerba` commands that validators suggest to fix an error.
    # Each one is followed by `yerba apply`, as `set`, `insert` and `delete` don't apply the Yerbafile rules on their own.
    # `yerba set` skips a missing key without `--if-missing` and an existing one with it, and ignores `--condition` with
    # it, so the commands point at the record's own selector. Removing the last item of a sequence deletes its key, as
    # yerba would leave an empty `[]` behind.
    #
    module YerbaCommand
      def self.set(file_path, selector, value, if_missing: false)
        command("set", file_path, selector, value, options: (if_missing ? ["--if-missing"] : []))
      end

      def self.delete(file_path, selector)
        command("delete", file_path, selector)
      end

      def self.remove(file_path, selector, value, count:)
        (count > 1) ? command("remove", file_path, selector, value) : delete(file_path, selector)
      end

      def self.delete_item(file_path, selector, index, count:)
        (count > 1) ? delete(file_path, "#{selector}[#{index}]") : delete(file_path, selector)
      end

      def self.selector(record, key)
        [record&.selector, key].compact_blank.join(".")
      end

      def self.command(name, file_path, *values, options: [])
        path = relative_path(file_path)

        [
          "bundle exec yerba #{name} #{path}", *values.map { |value| quote(value) }, *options,
          "&& bundle exec yerba apply #{path}"
        ].join(" ")
      end

      def self.relative_path(file_path)
        file_path.to_s.delete_prefix("#{Rails.root}/")
      end

      def self.quote(value)
        %("#{value.to_s.gsub(/[\\"$`]/) { |character| "\\#{character}" }}")
      end
    end
  end
end
