# frozen_string_literal: true

module Static
  module Validators
    # open_time and close_time are times on open_date and close_date, so they
    # can't be used without the date they belong to.
    class CFPTimes
      PATTERNS = ["**/cfp.yml"].freeze

      TIME_FIELDS = {"open_time" => "open_date", "close_time" => "close_date"}.freeze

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
            next if cfp[time_field].blank? || cfp[date_field].present?

            location = cfp.source_location(time_field)

            Static::Validators::Error.new(
              %(#{time_field} "#{cfp[time_field]}" needs #{date_field}, since it's the time on that day.),
              file_path: @file_path,
              line: location&.start_line || 1,
              end_line: location&.end_line
            )
          end
        end
      end

      private

      def cfps
        @cfps ||= Static::CFP.in_file(@file_path.to_s, document: @document).to_a
      end
    end
  end
end
