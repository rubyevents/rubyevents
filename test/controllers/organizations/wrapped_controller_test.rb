require "test_helper"

class Organizations::WrappedControllerTest < ActionDispatch::IntegrationTest
  test "should get index" do
    organization = organizations(:one)
    get organization_wrapped_index_path(organization_slug: organization.slug)
    assert_response :success
  end

  test "should render organization wrapped content" do
    organization = organizations(:one)
    get organization_wrapped_index_path(organization_slug: organization.slug)
    assert_select "h1", text: /2026/
  end

  test "involved-only organization renders community involvement" do
    organization = organizations(:two)
    series = EventSeries.create!(name: "Involved Wrap Series", slug: "involved-wrap-series", kind: :meetup)
    event = Event.create!(
      name: "Involved Wrap Conf",
      series: series,
      start_date: Date.new(Wrapped.current.year, 6, 1),
      end_date: Date.new(Wrapped.current.year, 6, 1),
      kind: :conference
    )
    EventInvolvement.create!(involvementable: organization, event: event, role: "Video Production")

    get organization_wrapped_index_path(organization_slug: organization.slug)

    assert_response :success
    assert_select "h3", text: /Community Involvement/
    assert_select "a[href=?]", event_path(event), text: /Involved Wrap Conf/
    assert_includes response.body, "Events Supported"
    refute_includes response.body, "No sponsorship data"
  end

  test "series involvement renders series link with period label" do
    organization = organizations(:three)
    series = EventSeries.create!(name: "Organized Wrap Series", slug: "organized-wrap-series", kind: :meetup)
    Event.create!(
      name: "Organized Wrap Meetup",
      series: series,
      start_date: Date.new(Wrapped.current.year, 4, 1),
      end_date: Date.new(Wrapped.current.year, 4, 1),
      kind: :meetup
    )
    EventInvolvement.create!(
      involvementable: organization,
      event_series: series,
      role: "Organizer",
      started_on: Date.new(Wrapped.current.year - 1, 1, 1),
      ended_on: Date.new(Wrapped.current.year, 12, 31)
    )

    get organization_wrapped_index_path(organization_slug: organization.slug)

    assert_response :success
    assert_select "h3", text: /Community Involvement/
    assert_select "a[href=?]", series_path(series), text: /Organized Wrap Series/
    assert_includes response.body, "#{Wrapped.current.year - 1} - #{Wrapped.current.year}"
  end

  test "returns 404 for unknown organization" do
    get organization_wrapped_index_path(organization_slug: "nonexistent")
    assert_response :not_found
  end
end
