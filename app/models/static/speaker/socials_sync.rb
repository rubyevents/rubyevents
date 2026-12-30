# frozen_string_literal: true

module Static
  class Speaker
    # Fills in the blank socials in data/speakers.yml with the ones from the profiles of signed-in speakers on rubyevents.org
    #
    class SocialsSync
      FIELDS = %w[twitter mastodon bluesky linkedin website speakerdeck].freeze

      Added = Data.define(:speaker, :field, :value)
      Conflict = Data.define(:speaker, :field, :current, :value)
      Invalid = Data.define(:speaker, :field)

      attr_reader :added, :conflicts, :invalid

      # profiles is an array of hashes like {"github" => "handle", "twitter" => "handle", "website" => ""}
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

          FIELDS.each { |field| sync(speaker, field, clean(field, profile[field])) }
        end

        Static::Speaker.save! if added.any?

        self
      end

      def report
        [
          "This pull request adds socials from the RubyEvents.org profiles of speakers who signed in.",
          list(added) { |entry| "`#{entry.value}`" },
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

      def clean(field, value)
        value = value.to_s.gsub(/\p{Cf}/, "").strip

        (field == "website") ? value : value.sub(/[?#].*\z/m, "").delete_suffix("/")
      end

      def comparable(value)
        value.gsub(/\p{Cf}/, "").strip.downcase.sub(%r{\Ahttps?://(www\.)?}, "").delete_prefix("@").delete_suffix("/")
      end

      def supported?(field, value)
        return false if value.match?(/[\s`]/)
        return supported_website?(value) if field == "website"

        value.match?(Regexp.new(SpeakerSchema.properties.fetch(field.to_sym).fetch(:pattern)))
      end

      def supported_website?(value)
        uri = URI.parse(value)

        uri.is_a?(URI::HTTP) && uri.host.to_s.include?(".") && !Static::Speaker.disallowed_website?(value)
      rescue URI::InvalidURIError
        false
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
