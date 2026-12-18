# frozen_string_literal: true

module Static
  module Validators
    # Keeps tier levels usable for ordering: every tier has a level, the first
    # level is 0 or 1, and each tier has the same level as the tier before it
    # or the next one up. Tiers sharing a level ("Travel Sponsor" and "Drinks
    # Sponsor") are fine, gaps and missing levels are not, since a tier without
    # a level sorts above every other tier.
    #
    class SponsorTierLevels
      PATTERNS = ["**/sponsors.yml"].freeze

      # Fills a missing level from the tier before it and closes the gaps,
      # keeping a first level of 0. Returns nil when the levels go down, as
      # the intended order can't be told from the file then.
      def self.expected_levels(levels)
        filled = levels.each_with_object([]) { |level, result| result << (level || result.last || 1) }
        return unless filled.each_cons(2).all? { |previous, current| current >= previous }

        start = filled.first&.zero? ? 0 : 1
        steps = filled.uniq

        filled.map { |level| steps.index(level) + start }
      end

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
          expected = self.class.expected_levels(tiers.map { |tier| tier["level"] })
          expected ? mismatch_errors(tiers, expected) : [descending_error(tiers)]
        end
      end

      def fix
        return unless applicable?

        changes = tier_groups.flat_map do |tiers|
          expected = self.class.expected_levels(tiers.map { |tier| tier["level"] })
          expected ? mismatches(tiers, expected) : []
        end
        return if changes.empty?

        changes.each do |tier, level|
          if tier["level"].nil?
            tier.set("level", level, before: "sponsors")
          else
            tier["level"] = level
          end
        end
        changes.first.first.save!

        {changed: changes.size, file_path: @file_path}
      end

      private

      def tier_groups
        @tier_groups ||= Static::Sponsor.in_file(@file_path.to_s, document: @document).map { |record| record.tiers.to_a }
      end

      def mismatches(tiers, expected)
        tiers.zip(expected).reject { |tier, level| tier["level"] == level }
      end

      def mismatch_errors(tiers, expected)
        mismatches(tiers, expected).map do |tier, level|
          problem = tier["level"].nil? ? "has no level" : "has level #{tier["level"]}"

          error(tier, %(tier "#{tier["name"]}" #{problem}, it should be #{level} so levels step by 1 in file order. Run `bin/rails validate:fix` to update it.))
        end
      end

      def descending_error(tiers)
        tier = tiers.each_cons(2).find { |previous, current| previous["level"] && current["level"] && current["level"] < previous["level"] }.last

        error(tier, %(tier "#{tier["name"]}" has level #{tier["level"]}, lower than the tier before it. Order the tiers from the highest level (0 or 1) down.))
      end

      def error(tier, message)
        location = tier.source_location("level") || tier.source_location

        Static::Validators::Error.new(message, file_path: @file_path, line: location&.start_line || 1, end_line: location&.end_line)
      end
    end
  end
end
