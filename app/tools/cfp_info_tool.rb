# frozen_string_literal: true

class CFPInfoTool < RubyLLM::Tool
  description "Get CFP (Call for Proposals) information for an event. Returns all CFPs with their links, dates, and status."

  parameter :event_query, description: "Event slug or name to find (e.g., 'tropical-on-rails-2026' or 'Tropical on Rails 2026')"

  def execute(event_query:)
    event = find_event(event_query)
    return {error: "Event not found for query: #{event_query}"} if event.nil?

    cfps = event.cfps.to_a

    return {event: event.title, cfps: [], message: "No CFPs found for this event"} if cfps.empty?

    {
      event: event.title,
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
