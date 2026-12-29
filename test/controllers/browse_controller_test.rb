require "test_helper"

class BrowseControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
  end

  test "language rows are empty without spoken languages" do
    sign_in_as @user

    get browse_url("language_rows")

    assert_response :success
    assert_no_match "More Talks in", response.body
  end

  test "language rows recommend talks in the user's spoken languages" do
    @user.update!(language_preferences: {"pt" => {"understands" => true}})
    sign_in_as @user

    get browse_url("language_rows")

    assert_response :success
    assert_match "More Talks in", response.body
  end

  test "closing CFPs skip events cancelled in event.yml" do
    cancelled_slug = "xoruby-salt-lake-city-2026"
    assert_equal "cancelled", Static::Event.find_by_slug(cancelled_slug).status

    attributes = {series: event_series(:rails_world), kind: "conference", ruby_focused: true, start_date: 1.month.from_now.to_date, end_date: 1.month.from_now.to_date, geocode_metadata: {}}
    cancelled_event = Event.create!(**attributes, name: "XO Ruby Salt Lake City 2026", slug: cancelled_slug)
    active_event = Event.create!(**attributes, name: "Active CFP Event", slug: "active-cfp-event")

    [cancelled_event, active_event].each do |event|
      event.cfps.create!(name: "Call for Proposals", link: "https://example.com/#{event.slug}", open_date: 1.week.ago, close_date: 1.week.from_now)
    end

    get browse_url("closing_cfps")

    assert_response :success
    assert_match "Active CFP Event", response.body
    assert_no_match "XO Ruby Salt Lake City 2026", response.body
  end
end
