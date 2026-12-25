# frozen_string_literal: true

class ListEventTalksTool < ApplicationTool
  description "List the talks of an event from its videos.yml, with their speakers, dates and recordings."
  parameter :event, description: "Event slug (e.g., 'railsconf-2024') or event name (e.g., 'RailsConf 2024')"
  paginated default: 50

  def execute(event:, limit: 50, offset: 0)
    record = Static::Event.find_by_slug(event)
    record ||= Static::Event.all.detect { |e| e.title&.downcase&.include?(event.downcase) }

    return {error: "Event '#{event}' not found. Use search_events to find its slug."} if record.nil?

    event_path = File.dirname(record.file_path)
    videos_file = File.join(event_path, "videos.yml")

    unless File.exist?(videos_file)
      return {error: "No videos.yml found for event '#{record.title}'"}
    end

    videos = Static::Talk.in_file(videos_file)

    {
      event_slug: record.slug,
      event_title: record.title,
      event_date: record.start_date&.to_s,
      videos_file: videos_file.sub(Rails.root.to_s + "/", ""),
      **paginate(:talks, videos, limit: limit, offset: offset) { |video| video_to_hash(video) }
    }
  rescue => e
    {error: e.message}
  end

  private

  def video_to_hash(video)
    {
      id: video.id,
      title: video.title,
      parent_talk: video.parent&.id,
      speakers: video.speakers,
      date: video.date,
      video_provider: video.video_provider,
      video_id: video.video_id,
      published_at: video.published_at,
      description: video.description&.truncate(200)
    }.compact
  end
end
