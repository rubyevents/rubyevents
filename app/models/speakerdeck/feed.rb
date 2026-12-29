# frozen_string_literal: true

require "rss"

module Speakerdeck
  class Feed
    Deck = Data.define(:title, :url, :description, :published_at)

    attr_reader :username

    def initialize(username)
      @username = username
    end

    def decks
      @decks ||= fetch_decks
    end

    private

    def fetch_decks
      response = Net::HTTP.get_response(URI("https://speakerdeck.com/#{username}.rss"))
      rss = RSS::Parser.parse(response.body, false)

      Array(rss&.items).map do |item|
        Deck.new(title: item.title, url: item.link, description: item.description, published_at: item.pubDate)
      end
    rescue Net::HTTPError, SocketError, Timeout::Error => e
      Rails.logger.error "Failed to fetch Speakerdeck feed for #{username}: #{e.message}"
      []
    rescue RSS::NotWellFormedError => e
      Rails.logger.error "Invalid RSS feed format for #{username}: #{e.message}"
      []
    end
  end
end
