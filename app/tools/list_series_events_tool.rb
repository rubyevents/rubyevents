# frozen_string_literal: true

class ListSeriesEventsTool < ApplicationTool
  description "List the events of an event series (a conference series or meetup group), newest first, with their file paths."
  parameter :event_series, description: "Event series slug (e.g., 'rails-world') or name (e.g., 'Rails World')"
  paginated default: 50

  def execute(event_series:, limit: 50, offset: 0)
    series = Static::EventSeries.find_by_slug(event_series)
    series ||= Static::EventSeries.all.detect { |s| s.name&.downcase&.include?(event_series.downcase) }

    return {error: "Event series '#{event_series}' not found. Use search_event_series to find its slug."} if series.nil?

    events = series.events.sort_by { |e| e.start_date || Date.new(1900) }.reverse

    {
      series_slug: series.slug,
      series_name: series.name,
      kind: series.kind,
      website: series.website,
      data_path: series.project_file_path,
      **paginate(:events, events, limit: limit, offset: offset) { |event| event_to_hash(event) }
    }
  rescue => e
    {error: e.message}
  end

  private

  def event_to_hash(event)
    base_path = File.dirname(event.project_file_path)

    {
      slug: event.slug,
      title: event.title,
      kind: event.kind,
      location: event.location,
      start_date: event.start_date&.to_s,
      end_date: event.end_date&.to_s,
      website: event.website,
      data_path: base_path,
      videos_file: "#{base_path}/videos.yml"
    }.compact
  end
end
