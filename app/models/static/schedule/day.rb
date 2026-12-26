# frozen_string_literal: true

module Static
  class Schedule
    class Day < Yerba::Record::Base
      identified_by :date, within: :event_id

      has_many :grid, nested: true, class_name: "Static::Schedule::Row"
    end
  end
end
