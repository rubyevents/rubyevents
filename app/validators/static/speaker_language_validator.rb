# frozen_string_literal: true

module Static
  # A talk added since the baseline (the merge base with main) has to set its `language` explicitly when the
  # implied default (English) can't be trusted: when one of its speakers has no earlier talk, or none of their
  # earlier talks were in English.
  #
  class SpeakerLanguageValidator < ActiveModel::Validator
    include GitBaseline

    def validate(talk)
      return if talk["talks"] || talk["language"].present?
      return unless self.class.baseline_ref && changed_since_baseline?(talk) && !baseline_talk?(talk)

      languages_by_speaker = baseline_languages
      new_speakers, known_speakers = speaker_names(talk).partition { |name| languages_by_speaker[name].nil? }
      other_languages = known_speakers.to_h { |name| [name, languages_by_speaker[name]] }.reject { |_name, languages| languages.include?(Language::DEFAULT) }
      return if new_speakers.empty? && other_languages.empty?

      talk.errors.add(:base, message(talk, new_speakers, other_languages), at: "id")
    end

    private

    def changed_since_baseline?(talk)
      self.class.changed_paths.nil? || self.class.changed_paths.include?(talk.project_file_path)
    end

    def baseline_talk?(talk)
      self.class.baseline_talk_ids.include?(talk.id) || (talk.old_id.present? && self.class.baseline_talk_ids.include?(talk.old_id))
    end

    # canonical speaker name => languages of the talks that were already there on the baseline
    def baseline_languages
      Yerba::Record::Validations.cached(self.class, :baseline_languages) do
        Static::Talk.all.each_with_object({}) do |talk, languages|
          next if talk["talks"] || !baseline_talk?(talk)

          speaker_names(talk).each { |name| (languages[name] ||= Set.new) << language_code(talk["language"]) }
        end
      end
    end

    def speaker_names(talk)
      Array(talk["speakers"]).reject(&:blank?).map { |name| canonical_name(name) }.uniq
    end

    def canonical_name(name)
      Yerba::Record::Validations.cached(self.class, :canonical_name, name) { Static::Speaker.find_by(name: name)&.name || name.to_s.strip }
    end

    def language_code(language)
      return Language::DEFAULT if language.blank?

      Yerba::Record::Validations.cached(self.class, :language_code, language) { Language.find(language)&.alpha2 || language }
    end

    def message(talk, new_speakers, other_languages)
      reasons = other_languages.map { |name, languages| %("#{name}" only gave talks in #{languages.map { |code| language_name(code) }.sort.to_sentence} so far) }
      reasons.unshift("#{new_speakers.map { |name| %("#{name}") }.to_sentence} #{new_speakers.one? ? "has" : "have"} no earlier talks") if new_speakers.any?

      %(The new talk "#{talk["id"]}" doesn't set a "language", but #{reasons.join(" and ")}, so English can't be assumed. Please add it explicitly, e.g. with `#{yerba_command(talk, suggested_language(other_languages))}`, or run `bin/rails talk_languages:backfill` to detect it from the talk's YouTube captions.)
    end

    def suggested_language(other_languages)
      codes = other_languages.values.flat_map(&:to_a).uniq

      language_name(codes.one? ? codes.first : Language::DEFAULT)
    end

    def language_name(code)
      Language.by_code(code) || code
    end

    # Without --if-missing, `yerba set` silently skips a key that isn't there yet. The talk's own selector is used
    # instead of a `--condition`, which `--if-missing` ignores. `yerba apply` then moves the new key into place.
    def yerba_command(talk, language)
      path = talk.project_file_path

      %(bundle exec yerba set #{path} "#{talk.selector}.language" "#{language}" --if-missing && bundle exec yerba apply #{path})
    end
  end
end
