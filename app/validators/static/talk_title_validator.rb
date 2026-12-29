# frozen_string_literal: true

module Static
  # A talk whose title is not known yet is titled after its kind and speakers, "Talk by Jane Doe" or
  # "Keynote by Jane Doe", never a placeholder like "TODO", "TBD" or "TBA".
  #
  # Only a talk whose speaker isn't known either has nothing to be titled after, so it is titled "TODO".
  #
  class TalkTitleValidator < ActiveModel::Validator
    PLACEHOLDER = /\A\W*(TODO|TBD|TBA)\W*\z/i
    UNKNOWN_TITLE = "TODO"

    def validate(talk)
      title = talk["title"]
      expected = expected_title(talk)
      return unless expected

      if expected == UNKNOWN_TITLE
        talk.errors.add(:title, %("#{title}" should be "#{UNKNOWN_TITLE}" while neither the talk's title nor its speaker is known. Run `bin/rails validate:fix` to rename it.))
      else
        talk.errors.add(:title, %("#{title}" is a placeholder. Until the talk's title is known, use "#{expected}". Run `bin/rails validate:fix` to rename it.))
      end
    end

    def fix(talk)
      expected = expected_title(talk)
      return 0 unless expected

      talk["title"] = expected

      1
    end

    private

    def expected_title(talk)
      return unless talk["title"].to_s.strip.match?(PLACEHOLDER)

      speakers = Array(talk["speakers"]).map { |name| name.to_s.strip }.reject { |name| name.blank? || name == ::Talk::StaticID::PLACEHOLDER_SPEAKER }
      expected = speakers.empty? ? UNKNOWN_TITLE : "#{::Talk::KIND_LABELS.fetch(talk["kind"].to_s, "Talk")} by #{speakers.to_sentence}"

      expected unless talk["title"] == expected
    end
  end
end
