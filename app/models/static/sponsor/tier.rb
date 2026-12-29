# frozen_string_literal: true

module Static
  class Sponsor
    class Tier < Yerba::Record::Base
      identified_by :name, within: %i[event_id event_series_id]

      has_one :event, through: :parent
      has_one :series, through: :parent

      has_many :sponsors, nested: true, class_name: "Static::Sponsor::Entry"
    end
  end
end
