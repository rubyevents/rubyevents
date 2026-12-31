# frozen_string_literal: true

module Static
  class BlueskyHandleValidator < ActiveModel::EachValidator
    def self.missing_domain?(handle)
      handle.present? && handle.exclude?(".")
    end

    def validate_each(record, attribute, value)
      return unless value.is_a?(String) && self.class.missing_domain?(value)

      record.errors.add(attribute, %("#{value}" has no domain, use the full handle instead, like "#{value}.bsky.social" or the speaker's own domain))
    end
  end
end
