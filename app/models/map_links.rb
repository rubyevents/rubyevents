# frozen_string_literal: true

module MapLinks
  PROVIDERS = %w[google apple openstreetmap].freeze

  def self.for(latitude:, longitude:, name: nil)
    coordinates = "#{latitude},#{longitude}"
    label = CGI.escape(name.to_s.strip).presence

    {
      "google" => "https://maps.google.com/?q=#{label || coordinates}&ll=#{coordinates}",
      "apple" => "https://maps.apple.com/?q=#{label || coordinates}&ll=#{coordinates}",
      "openstreetmap" => "https://www.openstreetmap.org/?#{"query=#{label}&" if label}mlat=#{latitude}&mlon=#{longitude}"
    }
  end
end
