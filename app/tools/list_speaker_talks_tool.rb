# frozen_string_literal: true

class ListSpeakerTalksTool < ApplicationTool
  description "List the talks of a speaker, newest first."
  parameter :speaker, description: "Speaker name, slug, alias or GitHub handle (e.g., 'Aaron Patterson' or 'tenderlove')"
  paginated default: 50

  def execute(speaker:, limit: 50, offset: 0)
    record = Static::Speaker.find_speaker(name: speaker, slug: speaker.parameterize)

    return {error: "Speaker '#{speaker}' not found. Use search_speakers to find them."} if record.nil?

    talks = record.talks.sort_by { |talk| talk.date.to_s }.reverse

    {
      speaker_name: record.name,
      speaker_slug: record.slug,
      **paginate(:talks, talks, limit: limit, offset: offset) { |talk| talk_to_hash(talk) }
    }
  rescue => e
    {error: e.message}
  end

  private

  def talk_to_hash(talk)
    {
      id: talk.id,
      title: talk.title,
      date: talk.date&.to_s,
      event_name: talk.event&.title,
      video_provider: talk.video_provider,
      video_id: talk.video_id,
      slides_url: talk["slides_url"].presence
    }.compact
  end
end
