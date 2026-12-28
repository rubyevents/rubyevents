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
end
