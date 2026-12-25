# frozen_string_literal: true

module Static
  module Validators
    # Tiers are grouped by name on the event sponsors page, so two tiers with
    # the same name in one file show up as one section.
    #
    class UniqueSponsorTierNames
      PATTERNS = ["**/sponsors.yml"].freeze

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

        tier_groups.flat_map do |tiers|
          tiers.group_by { |tier| tier["name"] }.values.select { |same| same.size > 1 }.flat_map do |first, *duplicates|
            first_line = first.source_location("name")&.start_line

            duplicates.map do |tier|
              location = tier.source_location("name") || tier.source_location

              Static::Validators::Error.new(
                %(tier name "#{tier["name"]}" is already used by the tier on line #{first_line}. Merge their sponsors into one tier or give the tiers distinct names.),
                file_path: @file_path,
                line: location&.start_line || 1,
                end_line: location&.end_line
              )
            end
          end
        end
      end

      private

      def tier_groups
        @tier_groups ||= Static::Sponsor.in_file(@file_path.to_s, document: @document).map { |record| record.tiers.to_a }
      end
    end
  end
end
