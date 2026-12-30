# frozen_string_literal: true

module Static
  class Sponsor < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/sponsors.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    schema do
      array :tiers, description: "List of sponsorship tiers", required: true do
        object do
          string :name, description: "Sponsorship Tier Name", required: false
          string :description, description: "Description of the sponsorship tier", required: false
          integer :level, description: "Sponsorship level (lower number indicates higher level)", required: false
          array :sponsors, description: "List of sponsors in this tier", required: true do
            object do
              string :name, description: "Sponsor Name", required: true
              string :slug, description: "Sponsor identifier slug", required: true
              string :website, description: "Sponsor's website URL", required: true
              string :description, description: "Description of the sponsor", required: false
              string :logo_url, description: "URL to the sponsor's logo image", required: false
              string :badge, description: "Sponsor badge text", required: false
              string :from, description: "When the sponsorship started (YYYY, YYYY-MM or YYYY-MM-DD), for a series' sponsors.yml", required: false, pattern: Involvement::PERIOD_PATTERN
              string :to, description: "When the sponsorship ended (YYYY, YYYY-MM or YYYY-MM-DD), for a series' sponsors.yml, omitted while it lasts", required: false, pattern: Involvement::PERIOD_PATTERN
            end
          end
        end
      end
    end

    identified_by within: :event_id

    belongs_to :event
    has_one :series, through: :event

    has_many :tiers, nested: true, class_name: "Static::Sponsor::Tier"
  end
end
