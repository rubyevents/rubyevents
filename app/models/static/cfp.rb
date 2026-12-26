# frozen_string_literal: true

module Static
  class CFP < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/cfp.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    schema do
      string :link, description: "CFP link", required: true
      string :name, description: 'Name for the CFP (default: "Call for Proposals")', required: false
      string :open_date, description: "CFP open date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :close_date, description: "CFP close date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
    end

    identified_by :link, within: :event_id, or_by: :name

    belongs_to :event
    has_one :series, through: :event
  end
end
