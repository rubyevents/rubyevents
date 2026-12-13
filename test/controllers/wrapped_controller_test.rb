require "test_helper"

class WrappedControllerTest < ActionDispatch::IntegrationTest
  setup do
    date = Date.new(Wrapped.current.year, 6, 15)
    events(:future_conference).update!(date: date, start_date: date, end_date: date)
  end

  test "index shows wrapped landing page" do
    get wrapped_path

    assert_response :success
    assert_select "h1", "2026"
  end

  test "index shows sign in link when not logged in" do
    get wrapped_path

    assert_response :success
    assert_select "a", text: /Sign in to see your Wrapped/
  end

  test "index shows view your wrapped link when logged in" do
    user = users(:one)
    sign_in_as(user)

    get wrapped_path

    assert_response :success
    assert_select "a[href=?]", profile_wrapped_index_path(profile_slug: user.slug), text: /View Your 2026 Wrapped/
  end

  test "index shows public user avatars" do
    user = users(:one)
    user.update!(wrapped_public: Wrapped.current.year)

    get wrapped_path

    assert_response :success
    assert_select "a[href=?]", profile_wrapped_index_path(profile_slug: user.slug)
  end

  test "index does not show users who shared a previous year" do
    user = users(:one)
    user.update!(wrapped_public: 2025)

    get wrapped_path

    assert_response :success
    assert_select "a[href=?]", profile_wrapped_index_path(profile_slug: user.slug), count: 0
  end

  test "index shows involved-only organizations in top supporters" do
    organization = organizations(:three)
    EventInvolvement.create!(involvementable: organization, event: events(:future_conference), role: "Organizer")

    Rails.cache.clear

    get wrapped_path

    assert_response :success
    assert_select "h2", text: "Top Supporters"
    assert_select "a[href=?]", organization_wrapped_index_path(organization_slug: organization.slug)
    assert_includes response.body, organization.name
  end

  test "index shows series-involved organizations in top supporters" do
    organization = organizations(:three)
    EventInvolvement.create!(involvementable: organization, event_series: event_series(:rails_world), role: "Organizer")

    Rails.cache.clear

    get wrapped_path

    assert_response :success
    assert_select "a[href=?]", organization_wrapped_index_path(organization_slug: organization.slug)
  end

  test "index shows series-sponsored organizations in top supporters" do
    organization = organizations(:three)
    Sponsor.create!(organization: organization, event_series: event_series(:rails_world), tier: "Supporter")

    Rails.cache.clear

    get wrapped_path

    assert_response :success
    assert_select "a[href=?]", organization_wrapped_index_path(organization_slug: organization.slug)
  end

  test "index excludes series sponsorships that ended before the series event" do
    organization = organizations(:three)
    Sponsor.create!(
      organization: organization,
      event_series: event_series(:rails_world),
      tier: "Supporter",
      started_on: Date.new(Wrapped.current.year - 1, 1, 1),
      ended_on: Date.new(Wrapped.current.year, 6, 14)
    )

    Rails.cache.clear

    get wrapped_path

    assert_response :success
    assert_select "a[href=?]", organization_wrapped_index_path(organization_slug: organization.slug), count: 0
  end

  test "audit requires sign in" do
    get wrapped_audit_path

    assert_redirected_to new_session_path
  end

  test "audit shows the year and events for that year" do
    sign_in_as users(:one)

    get wrapped_audit_path(year: 2026)

    assert_response :success
    assert_select "h1", text: /2026 Ruby Event Audit/
    assert_select "a", text: "Future Conference"
  end

  test "audit shows Mark as Attending for events not yet attended" do
    sign_in_as users(:one)

    get wrapped_audit_path(year: 2026)

    assert_select "button", text: /I was there/
  end

  test "audit shows I was there for events already participated in" do
    sign_in_as users(:one)
    users(:one).event_participations.create!(event: events(:future_conference), role: "attendee")

    get wrapped_audit_path(year: 2026)

    # Attended event shows green check "I was there" toggle button
    assert_select "#event_#{events(:future_conference).id} button", text: /I was there/, count: 1
    # Other (unattended) events show green plus "I was there" toggle button
    assert_select "button", text: /I was there/, minimum: 1
  end

  test "marking attendance from audit redirects back to the audit page" do
    sign_in_as users(:one)

    assert_difference -> { users(:one).event_participations.count }, 1 do
      post event_event_participations_url(events(:future_conference)),
        params: {role: "attendee", return_to: wrapped_audit_path(year: 2026)}
    end

    assert_redirected_to wrapped_audit_path(year: 2026)
    follow_redirect!
    # After marking attendance, event shows green check "I was there" toggle
    assert_select "#event_#{events(:future_conference).id} button", text: /I was there/, count: 1
  end

  test "removing attendance from audit redirects back to the audit page" do
    sign_in_as users(:one)
    users(:one).event_participations.create!(event: events(:future_conference), role: "attendee")

    assert_difference -> { users(:one).event_participations.count }, -1 do
      delete event_event_participation_url(events(:future_conference),
        users(:one).event_participations.find_by(event: events(:future_conference))),
        params: {return_to: wrapped_audit_path(year: 2026)}
    end

    assert_redirected_to wrapped_audit_path(year: 2026)
    follow_redirect!
    assert_select "button", text: /I was there/
  end
end
