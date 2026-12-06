# frozen_string_literal: true

module Static
  module Validators
    class EventDescriptionLength
      PATTERNS = [
        "**/event.yml"
      ].freeze

      MAXIMUM = 350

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
        return [] if event.nil? || event["kind"].to_s == "meetup"

        length = event["description"].to_s.strip.length
        return [] if length <= MAXIMUM

        location = event.source_location("description")

        [
          Static::Validators::Error.new(
            %(description is #{length} characters long, but it's shown in the event page header and on event cards, so please keep it to #{MAXIMUM} characters or fewer.),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        ]
      end

      private

      def event
        @event ||= Static::Event.in_file(@file_path.to_s, document: @document).first
      end
    end
  end
end
