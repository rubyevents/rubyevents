# frozen_string_literal: true

module Static
  class Involvement < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/involvements.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    PERIOD_PATTERN = "^\\d{4}(-\\d{2}(-\\d{2})?)?$"

    schema do
      string :name, description: "Role or involvement type (e.g., 'Organizer', 'Program Committee member')"

      array :users, description: "Person names involved in this role. In a series' involvements.yml, a name can carry the period it held the role", required: false do
        any_of do
          string
          object do
            string :name, description: "Person name"
            string :from, description: "When the role started (YYYY, YYYY-MM or YYYY-MM-DD)", required: false, pattern: PERIOD_PATTERN
            string :to, description: "When the role ended (YYYY, YYYY-MM or YYYY-MM-DD), omitted while it lasts", required: false, pattern: PERIOD_PATTERN
          end
        end
      end

      array :organizations, description: "Organization names involved in this role. In a series' involvements.yml, a name can carry the period it held the role", required: false do
        any_of do
          string
          object do
            string :name, description: "Organization name"
            string :from, description: "When the role started (YYYY, YYYY-MM or YYYY-MM-DD)", required: false, pattern: PERIOD_PATTERN
            string :to, description: "When the role ended (YYYY, YYYY-MM or YYYY-MM-DD), omitted while it lasts", required: false, pattern: PERIOD_PATTERN
          end
        end
      end
    end

    identified_by :name, within: :event_id

    belongs_to :event
    has_one :series, through: :event

    references :users, class_name: "Static::Speaker"

    include InvolvementValidations
  end
end
