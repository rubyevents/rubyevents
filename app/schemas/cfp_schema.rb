# frozen_string_literal: true

class CFPSchema < ApplicationSchema
  data_file "**/cfp.yml", selector: "[]"

  ISO8601_WITH_OFFSET = "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(Z|[+-]\\d{2}:\\d{2})$"

  string :link, description: "CFP link", required: true
  string :name, description: 'Name for the CFP (default: "Call for Proposals")', required: false
  string :open_date, description: "CFP open date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
  string :opens_at, description: "Exact time the CFP opens, on open_date (ISO 8601 with UTC offset, e.g. 2026-03-01T09:00:00+09:00)", required: false, pattern: ISO8601_WITH_OFFSET
  string :close_date, description: "CFP close date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
  string :closes_at, description: "Exact time the CFP closes, on close_date (ISO 8601 with UTC offset, e.g. 2026-05-01T23:59:00+09:00)", required: false, pattern: ISO8601_WITH_OFFSET
end
