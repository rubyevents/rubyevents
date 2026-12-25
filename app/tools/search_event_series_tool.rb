# frozen_string_literal: true

class SearchEventSeriesTool < ApplicationTool
  description "Search for event series (conference series and meetup groups) by name, slug or kind. Returns them with their file paths."
  parameter :query, description: "Search query (matches against name, slug, kind). Case-insensitive."
  paginated default: 25

  def execute(query:, limit: 25, offset: 0)
    series = Static::EventSeries.all

    if query.present?
      query_downcase = query.downcase
      series = series.select { |s|
        s.name&.downcase&.include?(query_downcase) ||
          s.slug&.downcase&.include?(query_downcase) ||
          s.kind&.downcase&.include?(query_downcase)
      }
    end

    paginate(:event_series, series, limit: limit, offset: offset) { |s| series_to_hash(s) }
  rescue => e
    {error: e.message}
  end

  private

  def series_to_hash(series)
    {
      slug: series.slug,
      name: series.name,
      kind: series.kind,
      website: series.website,
      twitter: series.twitter,
      language: series.language,
      youtube_channels: series.all_youtube_channels || [],
      events_count: series.events.size,
      data_path: series.project_file_path
    }.compact
  end
end
