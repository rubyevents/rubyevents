# frozen_string_literal: true

module Static
  class CFP < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/cfp.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    schema CFPSchema

    identified_by :link, within: :event_id, or_by: :name

    belongs_to :event
    has_one :series, through: :event

    tools do
      show :name, :link, :open_date, :close_date, :status, :project_file_path

      list_by :event
    end

    def status
      today = Date.current.iso8601
      open_date, close_date = self["open_date"].presence, self["close_date"].presence

      return "closed" if close_date && close_date < today
      return "upcoming" if open_date && open_date > today

      open_date ? "open" : "unknown"
    end
  end
end
