require "test_helper"

class Organization::WrappedDataTest < ActiveSupport::TestCase
  setup do
    @year = Wrapped.current.year
    @organization = organizations(:one)
    @series = EventSeries.create!(name: "Wrapped Data Series", slug: "wrapped-data-series", kind: :meetup)
  end

  test "supported_events unions sponsored and involved events without duplicates" do
    sponsored_event = create_event("Sponsored Conf", Date.new(@year, 3, 1))
    involved_event = create_event("Involved Conf", Date.new(@year, 6, 1))

    Sponsor.create!(organization: @organization, event: sponsored_event, tier: "gold")
    EventInvolvement.create!(involvementable: @organization, event: sponsored_event, role: "Video Production")
    EventInvolvement.create!(involvementable: @organization, event: involved_event, role: "Organizer")

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_equal [sponsored_event], wrapped_data.sponsored_events.to_a
    assert_equal [sponsored_event, involved_event], wrapped_data.supported_events
    assert_equal 2, wrapped_data.supported_events_count
    assert_equal 2, wrapped_data.locals[:supported_events_count]
    assert_equal [sponsored_event, involved_event], wrapped_data.locals[:supported_events]
  end

  test "involved-only organization has no sponsored events but supported events are present" do
    involved_event = create_event("Involved Only Conf", Date.new(@year, 5, 1))
    EventInvolvement.create!(involvementable: @organization, event: involved_event, role: "Organizer")

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_empty wrapped_data.sponsored_events
    assert_equal 0, wrapped_data.total_events_sponsored
    assert_equal [involved_event], wrapped_data.involved_events.to_a
    assert_equal [involved_event], wrapped_data.supported_events
  end

  test "series involvement active in the year expands to the series events in the year" do
    series_event = create_event("Series Meetup", Date.new(@year, 4, 1))
    involvement = EventInvolvement.create!(
      involvementable: @organization,
      event_series: @series,
      role: "Organizer",
      started_on: Date.new(@year - 1, 1, 1),
      ended_on: Date.new(@year, 12, 31)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_includes wrapped_data.involvements.to_a, involvement
    assert_equal [series_event], wrapped_data.involved_events.to_a
    assert_equal [series_event], wrapped_data.supported_events
  end

  test "series involvement that ended before the year is excluded" do
    create_event("Series Meetup", Date.new(@year, 4, 1))
    EventInvolvement.create!(
      involvementable: @organization,
      event_series: @series,
      role: "Organizer",
      started_on: Date.new(@year - 2, 1, 1),
      ended_on: Date.new(@year - 1, 12, 31)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_empty wrapped_data.involvements
    assert_empty wrapped_data.involved_events
    assert_empty wrapped_data.supported_events
  end

  test "series involvement active in the year with no series events that year adds no events" do
    involvement = EventInvolvement.create!(
      involvementable: @organization,
      event_series: @series,
      role: "Organizer",
      started_on: Date.new(@year - 1, 1, 1)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_includes wrapped_data.involvements.to_a, involvement
    assert_empty wrapped_data.involved_events
    assert_empty wrapped_data.supported_events
  end

  test "event involvement outside the year is excluded" do
    past_event = create_event("Past Conf", Date.new(@year - 1, 6, 1))
    EventInvolvement.create!(involvementable: @organization, event: past_event, role: "Organizer")

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_empty wrapped_data.involvements
    assert_empty wrapped_data.involved_events
    assert_empty wrapped_data.supported_events
  end

  test "series sponsorship active in the year expands to the series events in the year" do
    first_series_event = create_event("Series Sponsored Meetup", Date.new(@year, 4, 1))
    second_series_event = create_event("Series Sponsored Meetup 2", Date.new(@year, 5, 1))
    Sponsor.create!(
      organization: @organization,
      event_series: @series,
      tier: "supporter",
      started_on: Date.new(@year - 1, 1, 1)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_equal [first_series_event, second_series_event], wrapped_data.sponsored_events.to_a
    assert_equal [first_series_event, second_series_event], wrapped_data.supported_events
    assert_equal [["supporter", 2]], wrapped_data.sponsor_tiers
  end

  test "series sponsorship that ended before the year is excluded" do
    create_event("Series Sponsored Meetup", Date.new(@year, 4, 1))
    Sponsor.create!(
      organization: @organization,
      event_series: @series,
      tier: "supporter",
      started_on: Date.new(@year - 2, 1, 1),
      ended_on: Date.new(@year - 1, 12, 31)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_empty wrapped_data.sponsored_events
    assert_empty wrapped_data.supported_events
    assert_empty wrapped_data.sponsor_tiers
  end

  test "series sponsorship active in the year with no series events that year adds no events or tiers" do
    Sponsor.create!(organization: @organization, event_series: @series, tier: "supporter")

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_empty wrapped_data.sponsored_events
    assert_empty wrapped_data.supported_events
    assert_empty wrapped_data.sponsor_tiers
  end

  test "series sponsorship only counts events within its period" do
    create_event("Before Sponsorship Meetup", Date.new(@year, 4, 1))
    during_event = create_event("During Sponsorship Meetup", Date.new(@year, 8, 1))
    Sponsor.create!(
      organization: @organization,
      event_series: @series,
      tier: "supporter",
      started_on: Date.new(@year, 6, 1),
      ended_on: Date.new(@year, 12, 31)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_equal [during_event], wrapped_data.sponsored_events.to_a
    assert_equal [["supporter", 1]], wrapped_data.sponsor_tiers
  end

  test "series involvement only counts events within its period" do
    create_event("Before Organizer Meetup", Date.new(@year, 4, 1))
    during_event = create_event("During Organizer Meetup", Date.new(@year, 8, 1))
    EventInvolvement.create!(
      involvementable: @organization,
      event_series: @series,
      role: "Organizer",
      started_on: Date.new(@year, 6, 1),
      ended_on: Date.new(@year, 12, 31)
    )

    wrapped_data = Organization::WrappedData.new(@organization)

    assert_equal [during_event], wrapped_data.involved_events.to_a
    assert_equal [during_event], wrapped_data.supported_events
  end

  private

  def create_event(name, start_date)
    Event.create!(
      name: name,
      series: @series,
      start_date: start_date,
      end_date: start_date,
      kind: :conference
    )
  end
end
