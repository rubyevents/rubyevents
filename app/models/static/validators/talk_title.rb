# frozen_string_literal: true

module Static
  module Validators
    # A talk whose title is not known yet is titled after its kind and speakers, "Talk by Jane Doe" or
    # "Keynote by Jane Doe", never a placeholder like "TODO", "TBD" or "TBA".
    #
    # Only a talk whose speaker isn't known either has nothing to be titled after, so it is titled "TODO".
    #
    class TalkTitle
      PATTERNS = [
        "**/videos.yml"
      ].freeze

      PLACEHOLDER = /\A\W*(TODO|TBD|TBA)\W*\z/i
      UNKNOWN_TITLE = "TODO"

      def initialize(file_path:, document: nil)
        @file_path = file_path
        @document = document
      end

      def applicable?
        return false unless File.exist?(@file_path)

        PATTERNS.any? do |pattern|
          File.fnmatch?(pattern, @file_path, File::FNM_PATHNAME | File::FNM_DOTMATCH)
        end
      end

      def errors
        @errors ||= validate
      end

      def validate
        return [] unless applicable?

        placeholder_titled.map do |node, expected|
          location = node.source_location("title")

          Static::Validators::Error.new(
            message(node, expected),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def fix
        return unless applicable?

        nodes = placeholder_titled
        return if nodes.empty?

        nodes.each { |node, expected| node["title"] = expected }
        videos_file.save!

        {changed: nodes.size, file_path: @file_path}
      end

      private

      def message(node, expected)
        if expected == UNKNOWN_TITLE
          %(title "#{node["title"]}" should be "#{UNKNOWN_TITLE}" while neither the talk's title nor its speaker is known. Run `bin/rails validate:fix` to rename it.)
        else
          %(title "#{node["title"]}" is a placeholder. Until the talk's title is known, use "#{expected}". Run `bin/rails validate:fix` to rename it.)
        end
      end

      def placeholder_titled
        videos_file.pairs.flat_map { |video, nested| [video, *nested] }.filter_map do |node|
          next unless node["title"].to_s.strip.match?(PLACEHOLDER)

          expected = expected_title(node)
          [node, expected] unless node["title"] == expected
        end
      end

      def expected_title(node)
        speakers = Array(node["speakers"]).map { |name| name.to_s.strip }.reject { |name| name.blank? || name == ::Talk::StaticID::PLACEHOLDER_SPEAKER }
        return UNKNOWN_TITLE if speakers.empty?

        "#{::Talk::KIND_LABELS.fetch(node["kind"].to_s, "Talk")} by #{speakers.to_sentence}"
      end

      def videos_file
        @videos_file ||= Static::Talk.in_file(@file_path, document: @document)
      end
    end
  end
end
