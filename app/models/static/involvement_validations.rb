# frozen_string_literal: true

module Static
  # The validations of the roles in an event and in a whole series
  #
  module InvolvementValidations
    extend ActiveSupport::Concern

    included do
      validates :users, "static/speaker_exists": true, on: :lint
      validates :name, presence: {message: "must be set when there are no organizations"}, unless: -> { self["organizations"].present? }
      validates_with Static::InvolvementNameValidator
    end
  end
end
