# frozen_string_literal: true

class CFPSchema < ApplicationSchema
  data_file "**/cfp.yml", selector: "[]"

  string :link, description: "CFP link", required: true
  string :name, description: 'Name for the CFP (default: "Call for Proposals")', required: false
  string :open_date, description: "CFP open date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
  string :open_time, description: "Time the CFP opens on open_date (HH:MM, in the CFP's timezone)", required: false, pattern: "^\\d{2}:\\d{2}$"
  string :close_date, description: "CFP close date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
  string :close_time, description: "Time the CFP closes on close_date (HH:MM, in the CFP's timezone)", required: false, pattern: "^\\d{2}:\\d{2}$"
  string :timezone, description: "IANA time zone identifier for open_time and close_time, e.g. Asia/Tokyo (default: the event's or series' timezone)", enum: TZInfo::Timezone.all_identifiers, required: false
end
