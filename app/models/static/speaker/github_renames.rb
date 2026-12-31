# frozen_string_literal: true

module Static
  class Speaker
    # Replaces the handles of renamed GitHub accounts in data/speakers.yml, and wherever a speaker is listed by handle.
    # When the profile shows another name, it becomes the speaker's name and the previous one an alias.
    #
    class GitHubRenames
      IGNORED_HANDLES = ["jacobcrofts"].freeze

      FULL_NAME_PATTERN = /\A[\p{L}\p{M}\p{N} .'’-]+\z/

      Rename = Data.define(:speaker, :from, :to, :name, :note)
      Skipped = Data.define(:speaker, :from, :to, :reason)

      attr_reader :applied, :skipped

      # renames is an array of hashes like {"from" => "old-handle", "to" => "new-handle"}
      # and profile_name returns the name on the GitHub profile for a handle
      def initialize(renames, profile_name: ->(_login) {}, ignored: IGNORED_HANDLES)
        @renames = renames.reject { |rename| ignored.include?(rename["from"].to_s.downcase) }
        @profile_name = profile_name
        @applied = []
        @skipped = []
      end

      def apply!
        renames.each { |rename| apply(rename["from"], rename["to"]) }
        save! if applied.any?

        self
      end

      def report
        [
          "#### Renamed GitHub accounts",
          applied.map { |rename| line(rename) }.join("\n").presence || "No handles to update.",
          ("These need a manual check:" if skipped.any?),
          skipped.map { |rename| "- #{rename.speaker}: `#{rename.from}` is now `#{rename.to}`, #{rename.reason}" }.join("\n").presence
        ].compact.join("\n\n") + "\n"
      end

      private

      attr_reader :renames, :profile_name

      def line(rename)
        [
          "- #{rename.speaker}: `#{rename.from}` is now [`#{rename.to}`](https://github.com/#{rename.to})",
          ("name changed to **#{rename.name}**" if rename.name),
          rename.note
        ].compact.join(", ")
      end

      def apply(from, to)
        speaker = Static::Speaker.find_by_github_handle(from)
        return if speaker.nil?

        reason = skip_reason(to)
        return skipped << Skipped.new(speaker: speaker.name, from: from, to: to, reason: reason) if reason

        previous_name = speaker.name
        previous_handle = speaker.github
        name = profile_name.call(to).to_s.squish

        speaker["github"] = to
        note = name_note(speaker, name)
        change_name(speaker, name) if note.nil? && new_name?(speaker, name)

        applied << Rename.new(speaker: previous_name, from: previous_handle, to: to, name: (speaker.name if speaker.name != previous_name), note: note)
      end

      def new_name?(speaker, name)
        name.present? && names_and_slugs(speaker).exclude?(name.downcase) && names_and_slugs(speaker).exclude?(slug_for(speaker, name))
      end

      def name_note(speaker, name)
        return unless new_name?(speaker, name)
        return "the profile says `#{name.delete("`")}`, which doesn't look like a full name" unless full_name?(speaker, name)

        "the profile says `#{name}`, which another speaker already uses" if taken?(speaker, name)
      end

      def full_name?(speaker, name)
        name.match?(FULL_NAME_PATTERN) && name.split.size >= [speaker.name.split.size, 2].min
      end

      def taken?(speaker, name)
        Static::Speaker.all.any? { |other| other.slug != speaker.slug && names_and_slugs(other).intersect?([name.downcase, slug_for(speaker, name)]) }
      end

      def names_and_slugs(speaker)
        [speaker, *Array(speaker["aliases"])].flat_map { |entry| [entry["name"].to_s.downcase, entry["slug"]] }
      end

      def change_name(speaker, name)
        speaker.add_alias(name: speaker.name, slug: speaker.slug) unless speaker.name.casecmp?(speaker.github)
        speaker["slug"] = slug_for(speaker, name)
        speaker["name"] = name
      end

      def slug_for(speaker, name)
        name.parameterize.presence || speaker["github"].parameterize
      end

      def skip_reason(login)
        return "which isn't a supported handle" unless login.to_s.match?(::User::GITHUB_HANDLE_PATTERN)

        "which another speaker already uses" if Static::Speaker.find_by_github_handle(login)
      end

      def save!
        references = renamed_references

        Static::Speaker.save!
        Static::Speaker.all.reset!

        references.each do |record, fields|
          fields.each { |field, value| record[field] = value }
          record.save!
        end
      end

      def renamed_references
        names = Static::Speaker.known_names.map(&:downcase).to_set
        handles = applied.to_h { |rename| [rename.from.downcase, rename.to] }.except(*names)

        Static::Speaker.inbound_references.each_with_object({}) do |reference, changes|
          next unless handles.key?(reference.value.to_s.downcase)

          field = reference.selector[/\A\w+/]
          changes[reference.record] ||= {}
          changes[reference.record][field] ||= replace(reference.record[field], handles)
        end
      end

      def replace(value, handles)
        case value
        when Array then value.map { |item| replace(item, handles) }
        when Hash then value.merge("name" => replace(value["name"], handles))
        else handles.fetch(value.to_s.downcase, value)
        end
      end
    end
  end
end
