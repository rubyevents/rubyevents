# frozen_string_literal: true

module Static
  module Validators
    class DuplicateYouTubeChannels
      def initialize(file_path:, document: nil)
        @file_path = file_path
        @document = document
      end

      PATTERNS = [
        "**/event.yml"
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

        event_channels = Array(event["youtube_channels"])
        return [] if event_channels.empty?

        series_ids = Array(event.series&.[]("youtube_channels")).map { |c| c["id"] }.to_set
        return [] if series_ids.empty?

        errors = []

        duplicates = event_channels.each_index.select { |index| event_channels[index].is_a?(Hash) && series_ids.include?(event_channels[index]["id"]) }

        duplicates.reverse.each_with_index do |index, removed|
          channel = event_channels[index]
          location = event.source_location("youtube_channels")
          command = YerbaCommand.delete_item(@file_path, "youtube_channels", index, count: event_channels.size - removed)

          errors << Static::Validators::Error.new(
            "youtube_channels contains channel \"#{channel["id"]}\" (#{channel["name"] || "unknown"}) which is already defined in series.yml — remove it from event.yml with `#{command}`",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        errors
      end

      private

      def event
        @event ||= Static::Event.in_file(@file_path.to_s, document: @document).first
      end
    end
  end
end
