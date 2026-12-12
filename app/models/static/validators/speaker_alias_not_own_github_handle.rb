# frozen_string_literal: true

module Static
  module Validators
    class SpeakerAliasNotOwnGitHubHandle
      def initialize(file_path:, document: nil)
        @file_path = file_path
        @document = document
      end

      PATTERNS = [
        "**/speakers.yml"
      ].freeze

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

        speakers.flat_map do |speaker|
          aliases = Array(speaker["aliases"])

          redundant_indexes(speaker).map do |index|
            location = speaker.source_location
            command = YerbaCommand.delete_item(@file_path, YerbaCommand.selector(speaker, "aliases"), index, count: aliases.size)

            Static::Validators::Error.new(
              %(Alias "#{aliases[index]["name"]}" on "#{speaker["name"]}" is redundant, it's already the GitHub handle and GitHub handles act as aliases. Run `bin/rails validate:fix` or `#{command}` to remove it.),
              file_path: @file_path,
              line: location&.start_line || 1,
              end_line: location&.end_line
            )
          end
        end
      end

      def fix
        return unless applicable?

        changed = speakers.sum do |speaker|
          indexes = redundant_indexes(speaker)
          next 0 if indexes.empty?

          if indexes.size == Array(speaker["aliases"]).size
            speaker.delete("aliases")
          else
            indexes.reverse_each { |index| speaker.node["aliases"].delete_at(index) }
          end

          indexes.size
        end

        return if changed.zero?

        speakers.save!

        {changed: changed, file_path: @file_path}
      end

      private

      def speakers
        @speakers ||= Static::Speaker.in_file(@file_path.to_s, document: @document)
      end

      def redundant_indexes(speaker)
        github = speaker["github"]
        return [] if github.blank?

        Array(speaker["aliases"]).each_index.select do |index|
          alias_entry = speaker["aliases"][index]

          alias_entry.is_a?(Hash) && alias_entry["name"]&.casecmp?(github)
        end
      end
    end
  end
end
