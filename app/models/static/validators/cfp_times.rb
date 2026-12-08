# frozen_string_literal: true

module Static
  module Validators
    # opens_at and closes_at are the exact times on open_date and close_date,
    # so they need that date and have to fall on it in their own UTC offset.
    class CFPTimes
      PATTERNS = ["**/cfp.yml"].freeze

      TIME_FIELDS = {"opens_at" => "open_date", "closes_at" => "close_date"}.freeze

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

        cfps.flat_map do |cfp|
          TIME_FIELDS.filter_map do |time_field, date_field|
            next if cfp[time_field].blank?

            message = mismatch(cfp, time_field, date_field)
            next unless message

            location = cfp.source_location(time_field)

            Static::Validators::Error.new(
              message,
              file_path: @file_path,
              line: location&.start_line || 1,
              end_line: location&.end_line
            )
          end
        end
      end

      private

      def mismatch(cfp, time_field, date_field)
        value = cfp[time_field].to_s
        time = ::CFP.parse_time(value)
        date = cfp[date_field].to_s

        if time.nil?
          %(#{time_field} "#{value}" is not an ISO 8601 time with a UTC offset, e.g. "2026-05-01T23:59:00+09:00".)
        elsif date.blank?
          %(#{time_field} "#{value}" needs #{date_field}, the day it falls on.)
        elsif time.to_date.iso8601 != date
          %(#{time_field} "#{value}" falls on #{time.to_date.iso8601}, but #{date_field} is "#{date}".)
        end
      end

      def cfps
        @cfps ||= Static::CFP.in_file(@file_path.to_s, document: @document).to_a
      end
    end
  end
end
