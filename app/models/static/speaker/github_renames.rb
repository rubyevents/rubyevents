# frozen_string_literal: true

module Static
  class Speaker
    # Replaces the handles of renamed GitHub accounts in data/speakers.yml, and wherever a speaker is listed by handle
    #
    class GitHubRenames
      IGNORED_HANDLES = ["jacobcrofts"].freeze

      Rename = Data.define(:speaker, :from, :to)
      Skipped = Data.define(:speaker, :from, :to, :reason)

      attr_reader :applied, :skipped

      # renames is an array of hashes like {"from" => "old-handle", "to" => "new-handle"}
      def initialize(renames, ignored: IGNORED_HANDLES)
        @renames = renames.reject { |rename| ignored.include?(rename["from"].to_s.downcase) }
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
          applied.map { |rename| "- #{rename.speaker}: `#{rename.from}` is now [`#{rename.to}`](https://github.com/#{rename.to})" }.join("\n").presence || "No handles to update.",
          ("These need a manual check:" if skipped.any?),
          skipped.map { |rename| "- #{rename.speaker}: `#{rename.from}` is now `#{rename.to}`, #{rename.reason}" }.join("\n").presence
        ].compact.join("\n\n") + "\n"
      end

      private

      attr_reader :renames

      def apply(from, to)
        speaker = Static::Speaker.find_by_github_handle(from)
        return if speaker.nil?

        reason = skip_reason(to)
        return skipped << Skipped.new(speaker: speaker.name, from: from, to: to, reason: reason) if reason

        applied << Rename.new(speaker: speaker.name, from: speaker.github, to: to)
        speaker["github"] = to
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
