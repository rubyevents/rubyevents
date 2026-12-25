# frozen_string_literal: true

class SpeakerTalksTool < RubyLLM::Tool
  description "Get all talks from a speaker by their name, slug, alias or GitHub handle."
  parameter :name, description: "Speaker name, slug, alias or GitHub handle (e.g., 'Aaron Patterson' or 'tenderlove')"

  def execute(name:)
    speaker = Static::Speaker.find_speaker(name: name, slug: name.parameterize)

    return {error: "Speaker '#{name}' not found in data/speakers.yml"} if speaker.nil?

    talks = speaker.talks.sort_by { |talk| talk.date.to_s }.reverse

    {
      speaker_name: speaker.name,
      speaker_slug: speaker.slug,
      talks_count: talks.size,
      talks: talks.map { |talk| talk_to_hash(talk) }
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
