# frozen_string_literal: true

require "test_helper"

class MapLinksTest < ActiveSupport::TestCase
  test "links to every provider" do
    links = MapLinks.for(name: "MGM Grand", latitude: 36.1036224, longitude: -115.1675744)

    assert_equal MapLinks::PROVIDERS, links.keys
    assert_equal "https://maps.google.com/?q=MGM+Grand&ll=36.1036224,-115.1675744", links["google"]
    assert_equal "https://maps.apple.com/?q=MGM+Grand&ll=36.1036224,-115.1675744", links["apple"]
    assert_equal "https://www.openstreetmap.org/?query=MGM+Grand&mlat=36.1036224&mlon=-115.1675744", links["openstreetmap"]
  end

  test "escapes the name" do
    links = MapLinks.for(name: "Café & Bar", latitude: 60.18, longitude: 24.92)

    assert_equal "https://maps.apple.com/?q=Caf%C3%A9+%26+Bar&ll=60.18,24.92", links["apple"]
  end

  test "falls back to the coordinates without a name" do
    links = MapLinks.for(latitude: 60.18, longitude: 24.92)

    assert_equal "https://maps.google.com/?q=60.18,24.92&ll=60.18,24.92", links["google"]
    assert_equal "https://maps.apple.com/?q=60.18,24.92&ll=60.18,24.92", links["apple"]
    assert_equal "https://www.openstreetmap.org/?mlat=60.18&mlon=24.92", links["openstreetmap"]
  end

  test "reads the coordinates of a link" do
    {
      "https://www.google.com/maps/place/Kino/@60.1,24.1,17z/data=!4m6!3m5!8m2!3d60.18!4d24.92!16s" => [60.18, 24.92],
      "https://www.google.com/maps/place/Kino/@60.18,24.92,17z" => [60.18, 24.92],
      "https://www.google.com/maps/search/60.18,+-24.92?entry=tts" => [60.18, -24.92],
      "https://maps.google.com/?q=Bar+&+Spa,60.18,24.92" => [60.18, 24.92],
      "https://maps.apple.com/place?address=1%20Street&coordinate=60.18%2C24.92&name=Kino" => [60.18, 24.92],
      "https://maps.app.goo.gl/abc123" => nil,
      "https://www.openstreetmap.org/node/1" => nil
    }.each do |url, coordinates|
      coordinates ? assert_equal(coordinates, MapLinks.coordinates(url), url) : assert_nil(MapLinks.coordinates(url), url)
    end

    MapLinks.for(name: "Kino", latitude: 60.18, longitude: 24.92).each_value { |url| assert_equal [60.18, 24.92], MapLinks.coordinates(url) }
  end

  test "expands a short link" do
    stub_request(:get, "https://maps.app.goo.gl/abc123").to_return(status: 302, headers: {"Location" => "https://www.google.com/maps/place/Kino"})

    assert MapLinks.short?("https://maps.app.goo.gl/abc123")
    assert_equal "https://www.google.com/maps/place/Kino", MapLinks.expand("https://maps.app.goo.gl/abc123")
  end

  test "raises for a short link that doesn't exist or can't be reached" do
    stub_request(:get, "https://maps.app.goo.gl/gone").to_return(status: 404)
    stub_request(:get, "https://maps.app.goo.gl/slow").to_timeout

    assert_match(/HTTP 404/, assert_raises(MapLinks::ExpandError) { MapLinks.expand("https://maps.app.goo.gl/gone") }.message)
    assert_raises(MapLinks::ExpandError) { MapLinks.expand("https://maps.app.goo.gl/slow") }
  end
end
