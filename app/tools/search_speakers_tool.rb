# frozen_string_literal: true

class SearchSpeakersTool < ApplicationTool
  include SpeakersFileCheck

  description "Search for speakers by name, slug, alias, GitHub or Twitter handle. Returns them with their social profiles."
  parameter :query, description: "Search query (matches against name, slug, github, twitter, aliases). Case-insensitive."
  paginated default: 25

  def execute(query:, limit: 25, offset: 0)
    q = query.downcase

    matches = speakers.filter_map do |speaker|
      entry = speaker.to_h

      searchable = [
        entry["name"],
        entry["slug"],
        entry["github"],
        entry["twitter"],
        entry["linkedin"],
        entry["bluesky"],
        entry["speakerdeck"]
      ]

      Array(entry["aliases"]).each do |a|
        searchable << a["name"] if a.is_a?(Hash)
        searchable << a["slug"] if a.is_a?(Hash)
      end

      next unless searchable.compact.any? { |v| v.to_s.downcase.include?(q) }

      speaker_to_hash(entry, speaker.index)
    end

    paginate(:speakers, matches, limit: limit, offset: offset, &:itself)
  rescue => e
    {error: e.message}
  end

  private

  def speaker_to_hash(entry, index)
    result = {
      index: index,
      name: entry["name"],
      slug: entry["slug"],
      github: entry["github"].presence,
      twitter: entry["twitter"].presence,
      linkedin: entry["linkedin"].presence,
      mastodon: entry["mastodon"].presence,
      bluesky: entry["bluesky"].presence,
      speakerdeck: entry["speakerdeck"].presence,
      website: entry["website"].presence
    }.compact

    aliases = Array(entry["aliases"]).filter_map { |a| a["name"] if a.is_a?(Hash) }
    result[:aliases] = aliases if aliases.any?

    result
  end
end
