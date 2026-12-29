# frozen_string_literal: true

class SpeakerdeckUserDecksTool < RubyLLM::Tool
  description "Fetch all slide decks from a speaker's SpeakerDeck profile. Lookup by speaker name, slug, alias or GitHub handle in data/speakers.yml."
  parameter :name, description: "Speaker name, slug, alias or GitHub handle (e.g., 'Aaron Patterson' or 'tenderlove')"

  def execute(name:)
    speaker = Static::Speaker.find_speaker(name: name, slug: name.parameterize)

    return {error: "Speaker '#{name}' not found in data/speakers.yml"} if speaker.nil?

    username = speaker["speakerdeck"]

    return {error: "Speaker '#{speaker.name}' has no SpeakerDeck username configured"} if username.blank?

    decks = Speakerdeck::Feed.new(username).decks

    {
      speaker_name: speaker.name,
      speaker_slug: speaker.slug,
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
