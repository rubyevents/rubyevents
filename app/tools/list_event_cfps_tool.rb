# frozen_string_literal: true

class ListEventCfpsTool < ApplicationTool
  description "List the CFPs (Calls for Proposals) of an event with their links, dates and status (open, closed, upcoming or unknown)."

  parameter :event, description: "Event slug or name (e.g., 'tropical-on-rails-2026' or 'Tropical on Rails 2026')"

  def execute(event:)
    record = find_event(event)
    return {error: "Event '#{event}' not found. Use search_events to find its slug."} if record.nil?

    cfps = record.cfps.to_a

    return {event: record.title, cfps: [], message: "No CFPs found for this event"} if cfps.empty?

    {
      event: record.title,
      cfp_file: cfps.first.project_file_path,
      cfps: cfps.map { |cfp| format_cfp(cfp) }
    }
  rescue => e
    {error: e.message}
  end

  private

  def find_event(query)
    Static::Event.find_by_slug(query) ||
      Static::Event.find_by_slug(query.parameterize) ||
      Static::Event.all.detect { |event| event.title&.downcase&.include?(query.downcase) }
  end

  def format_cfp(cfp)
    {
      name: cfp["name"],
      link: cfp["link"],
      open_date: cfp["open_date"],
      close_date: cfp["close_date"],
      status: cfp_status(cfp)
    }
  end

  def cfp_status(cfp)
    today = Date.current
    open_date = cfp["open_date"] ? Date.parse(cfp["open_date"]) : nil
    close_date = cfp["close_date"] ? Date.parse(cfp["close_date"]) : nil

    if close_date && today > close_date
      "closed"
    elsif open_date && today < open_date
      "upcoming"
    elsif open_date && (close_date.nil? || today <= close_date)
      "open"
    else
      "unknown"
    end
  end
end
