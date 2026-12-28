# frozen_string_literal: true

require "test_helper"

class Static::MapLinksValidatorTest < ActiveSupport::TestCase
  include StaticDataSandbox

  GOOGLE = "https://maps.app.goo.gl/abc123"
  APPLE = "https://maps.apple.com/?q=Caf%C3%A9+%26+Bar&ll=60.18,24.92"
  OPENSTREETMAP = "https://www.openstreetmap.org/?query=Caf%C3%A9+%26+Bar&mlat=60.18&mlon=24.92"
  ALL = {"google" => GOOGLE, "apple" => APPLE, "openstreetmap" => OPENSTREETMAP}.freeze

  test "allows all three links, no maps and only blank links" do
    [ALL, nil, {"google" => "", "apple" => ""}].each do |maps|
      with_venue(place(maps)) { |path| assert_empty errors_for(path) }
    end
  end

  test "flags missing and blank links" do
    with_venue(place({"google" => GOOGLE, "apple" => ""})) do |path|
      line, message = errors_for(path).sole

      assert_equal 13, line
      assert_equal %(maps of "Café & Bar" is missing apple and openstreetmap, map links need all of google, apple, and openstreetmap. Run `bin/rails validate:fix` to add them from the coordinates.), message
    end
  end

  test "flags additional locations at their own maps" do
    with_venue(place(ALL).merge("locations" => [place(ALL), place({"apple" => APPLE}, name: "Hotel")])) do |path|
      line, message = errors_for(path).sole

      assert_operator line, :>, 30
      assert_match(/maps of "Hotel" is missing google and openstreetmap/, message)
    end
  end

  test "flags a link that points away from the coordinates and leaves it alone" do
    far = {**ALL, "apple" => "https://maps.apple.com/?q=Bar&ll=60.19,24.92"}

    with_venue(place(far).merge("locations" => [place(far, name: "Hotel")])) do |path|
      assert_equal ["Café & Bar", "Hotel"].map { |name| %(maps of "#{name}" links apple to a place 1112 m away from the coordinates, check which of the two is right.) }, errors_for(path).map(&:last)
      assert_empty fix(path)
    end
  end

  test "allows a link close to the coordinates" do
    with_venue(place({**ALL, "apple" => "https://maps.apple.com/?q=Bar&ll=60.183,24.92"})) { |path| assert_empty errors_for(path) }
  end

  test "fix adds the missing links and keeps existing ones" do
    [{"google" => GOOGLE}, {"google" => GOOGLE, "apple" => ""}, {"google" => GOOGLE, "openstreetmap" => OPENSTREETMAP}].each do |maps|
      with_venue(place(maps).merge("locations" => [place(maps)])) do |path|
        assert_equal [2], fix(path).map(&:last)

        fixed = Yerba.parse(File.read(path)).to_h

        assert_equal ALL, fixed["maps"]
        assert_equal ALL, fixed["locations"].first["maps"]
        assert_empty errors_for(path)
        assert_empty fix(path)
      end
    end
  end

  test "fix builds the google link from the name and coordinates" do
    with_venue(place({"apple" => APPLE})) do |path|
      fix(path)

      assert_equal "https://maps.google.com/?q=Caf%C3%A9+%26+Bar&ll=60.18,24.92", Yerba.parse(File.read(path)).to_h.dig("maps", "google")
    end
  end

  test "fix leaves venues without usable coordinates alone" do
    with_venue(place({"google" => GOOGLE}, latitude: 0.0, longitude: 0.0)) do |path|
      assert_empty fix(path)
      assert_no_match(/validate:fix/, errors_for(path).sole.last)
    end
  end

  private

  def errors_for(path)
    venue = Static::Venue.in_file(path).first
    venue.valid?

    venue.errors.map { |error| [venue.error_location(error)&.start_line, error.full_message] }
  end

  def fix(path)
    Yerba::Record.fix_all(Static::Venue.in_file(path), only: Static::MapLinksValidator)
  end

  def place(maps, name: "Café & Bar", latitude: 60.18, longitude: 24.92)
    address = {"street" => "Street 1", "city" => "City", "country" => "Finland", "country_code" => "FI", "display" => "Street 1, City"}

    {"name" => name, "kind" => "Hotel", "address" => address, "coordinates" => {"latitude" => latitude, "longitude" => longitude}, "maps" => maps}.compact
  end

  def with_venue(content)
    with_static_data_dir do |root|
      path = File.join(root, "data", "rubyconf", "2025", "venue.yml")

      FileUtils.mkdir_p(File.dirname(path))
      Yerba::Document.from(content.except("kind"), path: path).save!

      yield path
    end
  end
end
