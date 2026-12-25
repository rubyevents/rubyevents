# frozen_string_literal: true

class ListSpeakerDecksTool < ApplicationTool
  annotations open_world_hint: true

  description "List the slide decks on a speaker's SpeakerDeck profile."
  parameter :speaker, description: "Speaker name, slug, alias or GitHub handle (e.g., 'Aaron Patterson' or 'tenderlove')"

  def execute(speaker:)
    record = Static::Speaker.find_speaker(name: speaker, slug: speaker.parameterize)

    return {error: "Speaker '#{speaker}' not found. Use search_speakers to find them."} if record.nil?

    username = record["speakerdeck"]

    return {error: "Speaker '#{record.name}' has no SpeakerDeck username in data/speakers.yml"} if username.blank?

    decks = Speakerdeck::Feed.new(username).decks

    {
      speaker_name: record.name,
      speaker_slug: record.slug,
      username: username,
      profile_url: "https://speakerdeck.com/#{username}",
      deck_count: decks.size,
      decks: decks.map { |deck| deck_to_hash(deck) }
    }
  rescue => e
    {error: e.message}
  end

  private

  def deck_to_hash(deck)
    {
      title: deck.title,
      url: deck.url,
      description: deck.description&.strip,
      published_at: deck.published_at&.to_s
    }
  end
end
