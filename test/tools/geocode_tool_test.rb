# frozen_string_literal: true

require "test_helper"

class GeocodeToolTest < ActiveSupport::TestCase
  test "returns all map links for the coordinates" do
    Geocoder::Lookup::Test.add_stub("Party Hall", [
      {"coordinates" => [60.18, 24.92], "address" => "Helsinki, Finland", "place_id" => "abc"}
    ])

    result = GeocodeTool.new.execute(location: "Party Hall")

    assert_equal MapLinks.for(latitude: 60.18, longitude: 24.92), result[:maps]
  ensure
    Geocoder::Lookup::Test.stubs.delete("Party Hall")
  end
end
