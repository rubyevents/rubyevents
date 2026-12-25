# frozen_string_literal: true

module Static
  class Sponsor < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/sponsors.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    schema SponsorsSchema

    identified_by within: :event_id

    belongs_to :event
    has_one :series, through: :event

    has_many :tiers, nested: true, class_name: "Static::Sponsor::Tier"
  end
end
