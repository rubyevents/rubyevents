# frozen_string_literal: true

module Static
  class Speaker
    class SocialsSync
      FIELDS = %w[twitter mastodon bluesky linkedin speakerdeck].freeze

      Added = Data.define(:speaker, :field, :value)
      Conflict = Data.define(:speaker, :field, :current, :value)
      Invalid = Data.define(:speaker, :field)

      attr_reader :added, :conflicts, :invalid

      def initialize(profiles)
        @profiles = profiles
        @added = []
        @conflicts = []
        @invalid = []
      end

      def apply!
        profiles.each do |profile|
          speaker = Static::Speaker.find_by_github_handle(profile["github"])
          next if speaker.nil?

          FIELDS.each { |field| sync(speaker, field, clean(profile[field])) }
        end

        Static::Speaker.save! if added.any?

        self
      end

      def report
        [
          "#### Socials from speaker profiles",
          list(added) { |entry| "`#{entry.value}`" } || "No blank socials to fill in.",
          ("These differ from `speakers.yml` and weren't changed:" if conflicts.any?),
          list(conflicts) { |entry| "`#{entry.current}` in `speakers.yml`, `#{entry.value}` on the profile" },
          ("These have an unsupported value on the profile:" if invalid.any?),
          list(invalid)
        ].compact.join("\n\n") + "\n"
      end

      private

      attr_reader :profiles

      def sync(speaker, field, value)
        return if value.blank?

        current = speaker[field].to_s
        return if comparable(current) == comparable(value)
        return invalid << Invalid.new(speaker: speaker.name, field: field) unless supported?(field, value)
        return conflicts << Conflict.new(speaker: speaker.name, field: field, current: current, value: value) if current.present?

        speaker[field] = value
        added << Added.new(speaker: speaker.name, field: field, value: value)
      end

      def clean(value)
        value.to_s.gsub(/\p{Cf}/, "").strip.sub(/[?#].*\z/m, "").delete_suffix("/")
      end

      def comparable(value)
        value.gsub(/\p{Cf}/, "").strip.downcase.sub(%r{\Ahttps?://(www\.)?}, "").delete_prefix("@").delete_suffix("/")
      end

      def supported?(field, value)
        return false if value.match?(/[\s`]/)

        value.match?(Regexp.new(SpeakerSchema.properties.fetch(field.to_sym).fetch(:pattern)))
      end

      def list(entries)
        entries.map { |entry|
          line = "- #{entry.speaker}, #{entry.field}"
          block_given? ? "#{line}: #{yield(entry)}" : line
        }.join("\n").presence
      end
    end
  end
end
