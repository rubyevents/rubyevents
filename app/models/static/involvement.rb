# frozen_string_literal: true

module Static
  class Involvement < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/involvements.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    schema InvolvementSchema

    identified_by :name, within: :event_id

    belongs_to :event
    has_one :series, through: :event

    references :users, class_name: "Static::Speaker"

    include InvolvementValidations
  end
end
