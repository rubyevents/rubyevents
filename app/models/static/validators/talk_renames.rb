# frozen_string_literal: true

module Static
  module Validators
    class TalkRenames
      include GitBaseline

      PATTERNS = [
        "**/videos.yml"
      ].freeze

      def initialize(file_path:, baseline: nil, document: nil)
        @file_path = file_path
        @baseline = baseline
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
        return [] unless changed_since_baseline?

        renamed_errors + disappeared_errors
      end

      def current
        @current ||= Static::Talk.in_file(@file_path, document: @document)
      end

      def renamed_talks
        @renamed_talks ||= missing_ids.each_with_object({}) do |id, result|
          video_id = baseline.find_by(id: id)&.[]("video_id")
          node = video_id.presence && current.find_by(video_id: video_id)

          result[node] = id if node
        end
      end

      def disappeared_ids
        missing_ids - renamed_talks.values
      end

      def fix
        return unless applicable?
        return unless changed_since_baseline?

        renames = renamed_talks.select { |node, _previous_id| node["old_id"].blank? }
        return if renames.empty?

        renames.each { |node, previous_id| node["old_id"] = previous_id }
        current.save!

        {changed: renames.size, file_path: @file_path}
      end

      private

      def baseline
        @baseline ||= begin
          document = self.class.baseline_file(relative_path)
          Static::Talk.in_file(relative_path, document: document) if document
        end
      end

      def missing_ids
        return [] if baseline.nil?

        baseline.ids - current.ids - current.old_ids - current.removed_ids
      end

      def renamed_errors
        renamed_talks.map do |node, previous_id|
          location = node.source_location("id")

          command = node["old_id"].blank? && YerbaCommand.set(@file_path, YerbaCommand.selector(node, "old_id"), previous_id, if_missing: true)
          fix = command ? "Run `bin/rails validate:fix` or `#{command}` to write it for you." : "Run `bin/rails talk_ids:backfill_old_ids` to write it for you."

          Static::Validators::Error.new(
            %(id "#{node["id"]}" was renamed from "#{previous_id}", but the previous id wasn't kept. Production still knows this talk as "#{previous_id}", so it needs `old_id: "#{previous_id}"` to migrate its record on the next seed. #{fix}),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def disappeared_errors
        disappeared_ids.map do |id|
          Static::Validators::Error.new(
            %(id "#{id}" disappeared from this file without being kept as an old_id. If the talk was renamed, please add `old_id: "#{id}"` to the renamed entry so its production record can be migrated on the next seed. If the talk was removed on purpose, list it under `removed_talk_ids` in event.yml.),
            file_path: @file_path,
            line: 1
          )
        end
      end
    end
  end
end
