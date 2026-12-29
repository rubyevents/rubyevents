# frozen_string_literal: true

require "test_helper"

class Static::VenueTest < ActiveSupport::TestCase
  include StaticDataSandbox

  HELSINKI = {"latitude" => 60.18, "longitude" => 24.92}.freeze
  BERLIN = {"latitude" => 52.52, "longitude" => 13.405}.freeze
  PLACE_LINKS = {
    "google" => "https://maps.app.goo.gl/abc123",
    "apple" => "https://maps.apple.com/place?place-id=I1B5386B3F741F78A",
    "openstreetmap" => "https://www.openstreetmap.org/node/1"
  }.freeze

  test "changing the coordinates updates all map links" do
    with_venue(place("Kino", HELSINKI, PLACE_LINKS)) do |venue, path|
      venue["coordinates.latitude"] = 52.52
      venue["coordinates.longitude"] = 13.405
      venue.save!

      assert_equal links("Kino", BERLIN), read(path)["maps"]
      assert_equal links("Kino", BERLIN), venue["maps"]
    end
  end

  test "changing the coordinates adds map links when there are none" do
    with_venue(place("Kino", HELSINKI).merge("url" => "https://example.com")) do |venue, path|
      venue["coordinates"] = BERLIN
      venue.save!

      assert_equal links("Kino", BERLIN), read(path)["maps"]
      assert_equal %w[coordinates maps url], read(path).keys.last(3)
    end
  end

  test "keeps a map link that is changed along with the coordinates" do
    with_venue(place("Kino", HELSINKI, links("Kino", HELSINKI))) do |venue, path|
      venue["coordinates"] = BERLIN
      venue["maps.apple"] = PLACE_LINKS["apple"]
      venue.save!

      assert_equal links("Kino", BERLIN).merge("apple" => PLACE_LINKS["apple"]), read(path)["maps"]
    end
  end

  test "keeps the map links when the coordinates stay the same" do
    with_venue(place("Kino", HELSINKI, PLACE_LINKS)) do |venue, path|
      venue["name"] = "Korjaamo Kino"
      venue["coordinates"] = HELSINKI
      venue.save!

      assert_equal PLACE_LINKS, read(path)["maps"]
    end
  end

  test "doesn't add map links to an untouched venue without any" do
    with_venue(place("Kino", HELSINKI)) do |venue, path|
      venue["name"] = "Korjaamo Kino"
      venue.save!

      assert_not read(path).key?("maps")
    end
  end

  test "updates only the location that moved" do
    content = place("Kino", HELSINKI, PLACE_LINKS).merge("locations" => [
      place("Hotel", HELSINKI, PLACE_LINKS).merge("kind" => "Hotel"),
      place("Bar", HELSINKI, PLACE_LINKS).merge("kind" => "Afterparty")
    ])

    with_venue(content) do |venue, path|
      venue.document["locations[1].coordinates.latitude"] = 52.52
      venue.document["locations[1].coordinates.longitude"] = 13.405
      venue.save!

      assert_equal PLACE_LINKS, read(path)["maps"]
      assert_equal [PLACE_LINKS, links("Bar", BERLIN)], read(path)["locations"].pluck("maps")
    end
  end

  test "adds map links to a new location and keeps the ones of a location that shifted" do
    content = place("Kino", HELSINKI, PLACE_LINKS).merge("locations" => [place("Hotel", HELSINKI, PLACE_LINKS).merge("kind" => "Hotel")])

    with_venue(content) do |venue, path|
      venue["locations"] = [place("Bar", BERLIN).merge("kind" => "Afterparty"), *venue["locations"]]
      venue.save!

      assert_equal [links("Bar", BERLIN), PLACE_LINKS], read(path)["locations"].pluck("maps")
    end
  end

  test "creates a venue with map links" do
    with_static_data_dir do |root|
      path = File.join(root, "data", "rubyconf", "2025", "venue.yml")
      FileUtils.mkdir_p(File.dirname(path))

      venue = Static::Venue.new(place("Kino", HELSINKI))
      venue.stub(:persist_path, path) { venue.save! }

      assert_equal links("Kino", HELSINKI), read(path)["maps"]
    end
  end

  private

  def links(name, coordinates)
    MapLinks.for(name: name, latitude: coordinates["latitude"], longitude: coordinates["longitude"])
  end

  def place(name, coordinates, maps = nil)
    address = {"street" => "Street 1", "city" => "City", "country" => "Finland", "country_code" => "FI", "display" => "Street 1, City"}

    {"name" => name, "address" => address, "coordinates" => coordinates, "maps" => maps}.compact
  end

  def read(path)
    Yerba.parse(File.read(path)).to_h
  end

  def with_venue(content)
    with_static_data_dir do |root|
      path = File.join(root, "data", "rubyconf", "2025", "venue.yml")

      FileUtils.mkdir_p(File.dirname(path))
      Yerba::Document.from(content, path: path).save!

      yield Static::Venue.in_file(path).first, path
    end
  end
end
