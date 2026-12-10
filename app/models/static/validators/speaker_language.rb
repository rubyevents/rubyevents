# frozen_string_literal: true

module Static
  module Validators
    # A talk added since the baseline (the merge base with main) has to set its `language` explicitly when the
    # implied default (English) can't be trusted: when one of its speakers has no earlier talk, or none of their
    # earlier talks were in English.
    #
    class SpeakerLanguage
      include GitBaseline

      PATTERNS = [
        "**/videos.yml"
      ].freeze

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
        return [] unless self.class.baseline_ref
        return [] unless changed_since_baseline?

        videos_file.filter_map do |talk|
          next if talk["talks"] || talk.language_set?
          next if self.class.baseline_talk?(talk)

          speakers = speaker_names(talk)
          next if speakers.empty?

          new_speakers, other_language_speakers = speakers.filter_map { |name|
            languages = self.class.baseline_languages_by_speaker[name]

            if languages.nil?
              [:new, name]
            elsif !languages.include?(Language::DEFAULT)
              [:other, name, languages]
            end
          }.partition { |kind, *| kind == :new }

          next if new_speakers.empty? && other_language_speakers.empty?

          location = talk.source_location("id")

          Static::Validators::Error.new(
            message(talk, new_speakers.map(&:second), other_language_speakers),
            file_path: @file_path,
            line: location&.start_line || 1,
            end_line: location&.end_line
          )
        end
      end

      def self.baseline_talk?(talk)
        baseline_talk_ids.include?(talk.id) || (talk.old_id.present? && baseline_talk_ids.include?(talk.old_id))
      end

      # Languages of every talk that was already there on the baseline, by canonical speaker name
      def self.baseline_languages_by_speaker
        @baseline_languages_by_speaker ||= Static::Talk.all.each_with_object({}) do |talk, result|
          next if talk["talks"]
          next unless baseline_talk?(talk)

          languages = talk.languages.presence&.map { |language| language_code(language) } || [Language::DEFAULT]

          Array(talk["speakers"]).each do |name|
            (result[canonical_speaker_name(name)] ||= Set.new).merge(languages)
          end
        end
      end

      def self.canonical_speaker_name(name)
        @canonical_speaker_names ||= {}
        @canonical_speaker_names[name] ||= Static::Speaker.find_by(name: name)&.name || name.to_s.strip
      end

      def self.language_code(language)
        return Language::DEFAULT if language.blank?

        @language_codes ||= {}
        @language_codes[language] ||= Language.find(language)&.alpha2 || language
      end

      def self.warmup
        super
        baseline_languages_by_speaker if baseline_ref
      end

      def self.reset!
        super
        @baseline_languages_by_speaker = nil
        @canonical_speaker_names = nil
      end

      private

      def videos_file
        @videos_file ||= Static::Talk.in_file(@file_path, document: @document)
      end

      def speaker_names(talk)
        Array(talk["speakers"]).reject(&:blank?).map { |name| self.class.canonical_speaker_name(name) }.uniq
      end

      def message(talk, new_speakers, other_language_speakers)
        reasons = []
        reasons << "#{new_speakers.map { |name| %("#{name}") }.to_sentence} #{new_speakers.one? ? "has" : "have"} no earlier talks" if new_speakers.any?

        other_language_speakers.each do |_kind, name, languages|
          names = languages.map { |code| Language.by_code(code) || code }.sort.to_sentence
          reasons << %("#{name}" only gave talks in #{names} so far)
        end

        language = suggested_language(other_language_speakers)

        %(The new talk "#{talk["id"]}" doesn't set a "language", but #{reasons.join(" and ")}, so English can't be assumed. Please add it explicitly, e.g. with `#{yerba_command(talk, language)}`, or run `bin/rails talk_languages:backfill` to detect it from the talk's YouTube captions.)
      end

      # The speakers' language when they all only spoke the same one so far, English otherwise
      def suggested_language(other_language_speakers)
        languages = other_language_speakers.flat_map { |_kind, _name, codes| codes.to_a }.uniq
        code = (languages.one? ? languages.first : Language::DEFAULT)

        Language.by_code(code) || code
      end

      # Without --if-missing, `yerba set` silently skips a key that isn't there yet. The talk's own selector is used
      # instead of a `--condition`, which `--if-missing` ignores. `yerba apply` then moves the new key into place.
      def yerba_command(talk, language)
        %(bundle exec yerba set #{relative_path} "#{talk.selector}.language" "#{language}" --if-missing && bundle exec yerba apply #{relative_path})
      end
    end
  end
end
