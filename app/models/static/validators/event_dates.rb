# frozen_string_literal: true

module Static
  module Validators
    class EventDates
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

        errors = []

        if event["start_date"].to_s.strip.empty?
          location = event.source_location("start_date")

          errors << Static::Validators::Error.new(
            "start_date is required at /start_date",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        if event["end_date"].to_s.strip.empty?
          location = event.source_location("end_date")

          errors << Static::Validators::Error.new(
            "end_date is required at /end_date",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        %w[start_date end_date].each do |field|
          value = event[field].to_s.strip
          next if value.empty? || valid_date?(value)

          location = event.source_location(field)

          errors << Static::Validators::Error.new(
            %(#{field} "#{value}" is not a date, use YYYY-MM-DD and set `date_precision` to "month" or "year" when the exact date is unknown),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        errors.concat(time_errors)
        errors.concat(continuity_errors)
      end

      private

      def time_errors
        time_fields = %w[start_time end_time].select { |field| event[field].present? }
        return [] if time_fields.empty?

        start_date = event["start_date"].to_s.strip
        end_date = event["end_date"].to_s.strip
        return [] unless valid_date?(start_date) && valid_date?(end_date) && start_date != end_date

        time_fields.map do |field|
          location = event.source_location(field)

          Static::Validators::Error.new(
            "#{field} is only for one-day events, this one runs from #{start_date} to #{end_date}. Put the hours of each day in its schedule.yml instead at /#{field}",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def continuity_errors
        errors = []

        pre_date = parse_date(event["pre_date"])
        start_date = parse_date(event["start_date"])
        end_date = parse_date(event["end_date"])
        post_date = parse_date(event["post_date"])

        return errors unless start_date && end_date

        if pre_date && pre_date >= start_date
          location = event.source_location("pre_date")
          errors << Static::Validators::Error.new(
            "pre_date (#{pre_date}) must be before start_date (#{start_date})",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        if start_date > end_date
          location = event.source_location("start_date")
          errors << Static::Validators::Error.new(
            "start_date (#{start_date}) must be on or before end_date (#{end_date})",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        if post_date && end_date >= post_date
          location = event.source_location("end_date")
          errors << Static::Validators::Error.new(
            "end_date (#{end_date}) must be before post_date (#{post_date})",
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end

        errors
      end

      def valid_date?(value)
        value.match?(/\A\d{4}-\d{2}-\d{2}\z/) && Date.iso8601(value)
      rescue Date::Error
        false
      end

      def parse_date(value)
        value = value.to_s.strip
        return nil if value.empty?

        Date.parse(value)
      rescue Date::Error
        nil
      end

      def event
        @event ||= Static::Event.in_file(@file_path.to_s, document: @document).first
      end
    end
  end
end
