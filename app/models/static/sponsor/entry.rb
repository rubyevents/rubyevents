# frozen_string_literal: true

module Static
  class Sponsor
    class Entry < Yerba::Record::Base
      identified_by :slug, within: %i[event_id event_series_id], or_by: :name

      has_one :event, through: :parent
      has_one :series, through: :parent

      validates :slug, "static/sponsor_slug": true
    end
  end
end
