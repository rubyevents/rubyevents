# frozen_string_literal: true

module Static
  module Validators
    class TalkLanguage
      PATTERNS = [
        "**/videos.yml"
      ].freeze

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

        pairs = videos_file.pairs.flat_map do |video, nested|
          [[video, nil]] + nested.map { |talk| [talk, video] }
        end

        both_set_errors(pairs.map(&:first)) + missing_language_errors(pairs)
      end

      private

      def both_set_errors(nodes)
        nodes.select { |node| node["language"].present? && node["languages"].present? }.map do |node|
          location = node.source_location("language")

          Static::Validators::Error.new(
            %("#{node["id"]}" sets both "language" and "languages". Keep only "languages", with the talk's main language first.),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def missing_language_errors(pairs)
        with_language = pairs.map(&:first).select { |node| language_set?(node) }
        return [] if with_language.empty?

        missing_language = pairs.select do |node, parent|
          next false if node["talks"] || language_set?(node)

          watchable?(node, parent)
        end.map(&:first)

        missing_language.map do |node|
          location = node.source_location("id")

          Static::Validators::Error.new(
            %(Other talks in this file already set an explicit "language", so please add one to "#{node["id"]}" as well, e.g. `language: "English"`, or run `bin/rails talk_languages:backfill` to detect it from the talk's YouTube captions. That way no talk is left guessing its language.),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def language_set?(node)
        node["language"].present? || node["languages"].present?
      end

      def videos_file
        @videos_file ||= Static::Talk.in_file(@file_path, document: @document)
      end

      def watchable?(node, parent)
        provider = node["video_provider"]
        provider = parent&.[]("video_provider") if provider == "parent"

        provider.in?(::Talk::WATCHABLE_PROVIDERS)
      end
    end
  end
end
