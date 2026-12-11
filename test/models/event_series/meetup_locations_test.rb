require "test_helper"

class EventSeries::MeetupLocationsTest < ActiveSupport::TestCase
  setup do
    @series = EventSeries.create!(name: "Test.rb", slug: "testrb", kind: :meetup)
  end

  test "groups meetups held at the same venue into one marker" do
    january = meetup("2020-01-14", venue: venue("Office A", 53.5469374, 10.0041271, address: "Street 1"))
    february = meetup("2020-02-11", venue: venue("Office A", 53.5469374, 10.0041271, address: "Street 1"))
    march = meetup("2020-03-10", venue: venue("Office B", 53.5624945, 9.9597118))

    markers = @series.meetup_locations.markers([january, february, march])

    assert_equal 2, markers.size

    office_a = markers.first
    assert_in_delta 53.54694, office_a[:latitude], 0.00001
    assert_equal ["Office A"], office_a[:names]
    assert_equal "Street 1", office_a[:address]
    assert_equal [february.name, january.name], office_a[:meetups].map { |data| data[:name] }
    assert_equal Router.event_path(february), office_a[:meetups].first[:url]

    assert_equal ["Office B"], markers.last[:names]
  end

  test "lists every venue name sharing the same coordinates" do
    first = meetup("2020-01-14", venue: venue("Old Name", 53.5, 10.0))
    second = meetup("2021-01-14", venue: venue("New Name", 53.5, 10.0))

    markers = @series.meetup_locations.markers([first, second])

    assert_equal 1, markers.size
    assert_equal ["New Name", "Old Name"], markers.first[:names]
  end

  test "skips meetups without venue coordinates" do
    without_venue = meetup("2020-01-14", venue: OpenStruct.new(exist?: false))
    without_coordinates = meetup("2020-02-11", venue: venue("Office", nil, nil))

    assert_empty @series.meetup_locations.markers([without_venue, without_coordinates])
  end

  private

  def meetup(date, venue:)
    event = Event.create!(name: "Test.rb #{date}", slug: "testrb-#{date}", series: @series, kind: :meetup, start_date: date, end_date: date)
    event.define_singleton_method(:venue) { venue }
    event
  end

  def venue(name, latitude, longitude, address: nil)
    OpenStruct.new(exist?: true, name: name, latitude: latitude, longitude: longitude, display_address: address)
  end
end
