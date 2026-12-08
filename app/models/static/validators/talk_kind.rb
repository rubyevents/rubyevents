# frozen_string_literal: true

module Static
  module Validators
    class TalkKind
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

        videos_file.pairs.flat_map do |video, nested|
          talk_errors(video) + nested.flat_map { |talk| talk_errors(talk) }
        end
      end

      def fix
        return unless applicable?

        nodes = videos_file.pairs.flat_map { |video, nested| [video, *nested] }.select { |node| redundant_kind?(node) }
        return if nodes.empty?

        nodes.each { |node| node.delete("kind") }
        videos_file.save!

        {changed: nodes.size, file_path: @file_path}
      end

      private

      DEFAULT_KIND = "talk"

      def videos_file
        @videos_file ||= Static::Talk.in_file(@file_path, document: @document)
      end

      def short?(node)
        duration = CueDuration.duration_in_seconds(node)
        duration && duration < TalkShortKind::SHORT_DURATION_THRESHOLD
      end

      def redundant_kind?(node)
        node["kind"].to_s.strip == DEFAULT_KIND && ::Talk::Kind.from_title(node["title"]).to_s == DEFAULT_KIND && !short?(node)
      end

      def talk_errors(node)
        kind = node["kind"].to_s.strip
        inferred = ::Talk::Kind.from_title(node["title"]).to_s

        if kind.empty?
          return [] if inferred == DEFAULT_KIND

          location = node.source_location("title")
          message = "kind is inferred as \"#{inferred}\" from the title but is not set explicitly. Add `kind: \"#{inferred}\"` to the entry if this is a \"#{inferred}\", e.g. with `#{YerbaCommand.set(@file_path, YerbaCommand.selector(node, "kind"), inferred, if_missing: true)}`. Otherwise you can explicitly set `kind: \"talk\"` if the title classifier didn't get it right."
        elsif redundant_kind?(node)
          location = node.source_location("kind")
          message = "kind: \"#{DEFAULT_KIND}\" is redundant because the title already classifies as \"#{DEFAULT_KIND}\". Run `bin/rails validate:fix` or `#{YerbaCommand.delete(@file_path, YerbaCommand.selector(node, "kind"))}` to remove it (only keep an explicit \"#{DEFAULT_KIND}\" to override a non-default classification)."
        else
          return []
        end

        [
          Static::Validators::Error.new(
            message,
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        ]
      end
    end
  end
end
