# frozen_string_literal: true

module Static
  module Validators
    # Keeps tier names comparable across events: the name ends in a singular
    # role ("Gold Sponsor", "Media Partner"), so "Gold" and "Gold Sponsors" both
    # become "Gold Sponsor". Only the role is singularized, other words keep
    # their form ("Drinks Sponsor", "Lightning Talks Sponsor").
    #
    class SponsorTierName
      PATTERNS = ["**/sponsors.yml"].freeze
      LAST_WORD = /[[:alpha:]]+(?=[^[:alpha:]]*\z)/
      GENERIC_TIER = "Sponsor"
      ROLES = %w[sponsor partner supporter organizer friend member patron donor backer contributor].freeze

      def self.normalize(name)
        name = name.to_s.strip
        return GENERIC_TIER if name.empty?

        role = name[LAST_WORD].to_s
        return name.sub(LAST_WORD, role.singularize) if ROLES.include?(role.singularize.downcase)

        "#{name} #{GENERIC_TIER}"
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
        mismatched_tiers.map do |tier, expected|
          location = tier.source_location("name") || tier.source_location
          problem = tier["name"].nil? ? "tier has no name, it" : %(tier name "#{tier["name"]}")

          Static::Validators::Error.new(
            %(#{problem} should be "#{expected}", so it groups with the same tier of other events. Run `bin/rails validate:fix` to update it.),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def fix
        return unless applicable?

        changes = mismatched_tiers
        return if changes.empty?

        changes.each { |tier, expected| tier.set("name", expected, before: tier.node.keys.first) }
        changes.first.first.save!

        {changed: changes.size, file_path: @file_path}
      end

      private

      def tiers
        @tiers ||= Static::Sponsor.in_file(@file_path.to_s, document: @document).flat_map { |record| record.tiers.to_a }
      end

      def mismatched_tiers
        return [] unless applicable?

        tiers.filter_map do |tier|
          name = tier["name"]
          expected = self.class.normalize(name)
          next if expected == name

          [tier, expected]
        end
      end
    end
  end
end
