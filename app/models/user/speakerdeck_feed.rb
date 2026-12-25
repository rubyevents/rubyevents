class User::SpeakerdeckFeed < ActiveRecord::AssociatedObject
  def username
    user.speakerdeck
  end

  def has_feed?
    username.present?
  end

  def feed
    return nil unless has_feed?

    @feed ||= Speakerdeck::Feed.new(username)
  end

  def decks
    return [] unless feed

    feed.decks
  end

  def unused_decks
    return [] unless feed

    used_urls = Talk.where.not(slides_url: [nil, ""]).pluck(:slides_url)

    decks.reject { |deck| used_urls.include?(deck.url) }
  end
end
