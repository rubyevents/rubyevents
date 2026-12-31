# frozen_string_literal: true

module Static
  class Speaker
    class SocialsSync
      FIELDS = %w[twitter mastodon bluesky linkedin speakerdeck].freeze

      Added = Data.define(:speaker, :field, :value)
      Conflict = Data.define(:speaker, :field, :current, :value)
      Shared = Data.define(:speaker, :field, :value, :reason)
      Invalid = Data.define(:speaker, :field, :reason)

      attr_reader :added, :conflicts, :shared, :invalid

      def initialize(profiles)
        @profiles = profiles
        @added = []
        @conflicts = []
        @shared = []
        @invalid = []
      end

      def apply!
        profiles_by_speaker.each do |speaker, profile|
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
          ("These don't belong to a single speaker and weren't added:" if shared.any?),
          list(shared) { |entry| "`#{entry.value}`, #{entry.reason}" },
          ("These have an unsupported value on the profile:" if invalid.any?),
          list(invalid, &:reason)
        ].compact.join("\n\n") + "\n"
      end

      private

      attr_reader :profiles

      def profiles_by_speaker
        @profiles_by_speaker ||= profiles.filter_map do |profile|
          speaker = Static::Speaker.find_by_github_handle(profile["github"])
          [speaker, profile] if speaker
        end
      end

      def sync(speaker, field, value)
        return if value.blank?

        current = speaker[field].to_s
        return if comparable(current) == comparable(value)
        return invalid << Invalid.new(speaker: speaker.name, field: field, reason: nil) unless supported?(field, value)

        if field == "bluesky" && Static::BlueskyHandleValidator.missing_domain?(value)
          return invalid << Invalid.new(speaker: speaker.name, field: field, reason: "`#{value}` has no domain, it could be `#{value}.bsky.social`")
        end

        return conflicts << Conflict.new(speaker: speaker.name, field: field, current: current, value: value) if current.present?

        reason = shared_reason(speaker, field, value)
        return shared << Shared.new(speaker: speaker.name, field: field, value: value, reason: reason) if reason

        speaker[field] = value
        added << Added.new(speaker: speaker.name, field: field, value: value)
      end

      def shared_reason(speaker, field, value)
        return "which is on the ignore list" if field == "speakerdeck" && Speakerdeck::SlidesScanner::IGNORED_HANDLES.include?(comparable(value))

        others = names_by_value(field)[comparable(value)] - [speaker.name]
        "which is also used by #{others.to_sentence}" if others.any?
      end

      def names_by_value(field)
        @names_by_value ||= {}
        @names_by_value[field] ||= (values_in_file(field) + values_on_profiles(field)).uniq.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
      end

      def values_in_file(field)
        Static::Speaker.all.map { |speaker| [comparable(speaker[field].to_s), speaker.name] }
      end

      def values_on_profiles(field)
        profiles_by_speaker.map { |speaker, profile| [comparable(clean(profile[field])), speaker.name] }
      end

      def clean(value)
        decode(value.to_s).gsub(/\p{Cf}/, "").strip.sub(/[?#].*\z/m, "").delete_suffix("/")
      end

      def decode(value)
        decoded = URI.decode_uri_component(value)
        decoded.valid_encoding? ? decoded : value
      rescue ArgumentError
        value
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
          ["- #{entry.speaker}, #{entry.field}", yield(entry)].compact.join(": ")
        }.join("\n").presence
      end
    end
  end
end
