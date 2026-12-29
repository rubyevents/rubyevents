# frozen_string_literal: true

module MapLinks
  PROVIDERS = %w[google apple openstreetmap].freeze
  SHORT_LINK = %r{\Ahttps?://(maps\.app\.goo\.gl|goo\.gl/maps)/}

  DECIMAL = /-?\d{1,3}\.\d+/
  COORDINATES = [
    /!3d(#{DECIMAL})!4d(#{DECIMAL})/,
    /[?&]mlat=(#{DECIMAL})&mlon=(#{DECIMAL})/,
    /[?&](?:ll|coordinate)=(#{DECIMAL}),\s*(#{DECIMAL})/,
    %r{[=,/]\s*(#{DECIMAL}),\s*(#{DECIMAL})(?=[&?]|\z)},
    /@(#{DECIMAL}),(#{DECIMAL})/
  ].freeze

  class ExpandError < StandardError; end

  def self.for(latitude:, longitude:, name: nil)
    coordinates = "#{latitude},#{longitude}"
    label = CGI.escape(name.to_s.strip).presence

    {
      "google" => "https://maps.google.com/?q=#{label || coordinates}&ll=#{coordinates}",
      "apple" => "https://maps.apple.com/?q=#{label || coordinates}&ll=#{coordinates}",
      "openstreetmap" => "https://www.openstreetmap.org/?#{"query=#{label}&" if label}mlat=#{latitude}&mlon=#{longitude}"
    }
  end

  def self.coordinates(url)
    decoded = CGI.unescape(url)

    COORDINATES.lazy.filter_map { |pattern| decoded.scan(pattern).last }.first&.map(&:to_f)
  end

  def self.short?(url)
    url.match?(SHORT_LINK)
  end

  def self.expand(url)
    uri = URI(url)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: 10) { |http| http.get(uri.request_uri) }

    response["location"] || raise(ExpandError, "#{url} doesn't lead anywhere (HTTP #{response.code})")
  rescue SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError => error
    raise ExpandError, "#{url} couldn't be expanded (#{error.message})"
  end
end
