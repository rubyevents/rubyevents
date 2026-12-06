require "test_helper"

class Profiles::WrappedControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:lazaro_nixon)
    sign_in_as(@user)

    talk = talks(:meetup_past_talk)
    TalkTopic.find_or_create_by!(talk: talk, topic: topics(:one))
    WatchedTalk.find_or_create_by!(user: @user, talk: talk) do |watched_talk|
      watched_talk.watched = true
      watched_talk.watched_at = Time.zone.local(Wrapped.current.year, 6, 15)
      watched_talk.progress_seconds = 1800
    end

    event = Event.create!(
      name: "Wrapped Test Conference",
      series: event_series(:railsconf),
      start_date: Date.new(Wrapped.current.year, 5, 1),
      end_date: Date.new(Wrapped.current.year, 5, 2),
      kind: :conference
    )
    EventParticipation.record(user: @user, event: event, role: :attendee)
  end

  test "should get wrapped page for user" do
    get profile_wrapped_index_path(profile_slug: @user.slug)
    assert_response :success
    assert_includes response.body, "2026"
    assert_includes response.body, "Wrapped"
    assert_includes response.body, @user.name
  end

  test "should show watching stats section" do
    get profile_wrapped_index_path(profile_slug: @user.slug)
    assert_response :success
    assert_includes response.body, "Your Watching Journey"
    assert_includes response.body, "Talks Watched"
  end

  test "should show top topics section" do
    get profile_wrapped_index_path(profile_slug: @user.slug)
    assert_response :success
    assert_includes response.body, "Your Top Topics"
  end

  test "should show events attended section" do
    get profile_wrapped_index_path(profile_slug: @user.slug)
    assert_response :success
    assert_includes response.body, "Events Attended"
  end

  test "should show closing page" do
    get profile_wrapped_index_path(profile_slug: @user.slug)
    assert_response :success
    assert_includes response.body, "That's a Wrap!"
    assert_includes response.body, "RubyEvents.org"
  end

  test "should generate og image" do
    skip "flaky test" if ENV["CI"]
    skip "Chrome not available" unless chrome_available?

    get og_image_profile_wrapped_index_path(profile_slug: @user.slug)
    assert_response :redirect
    assert_match %r{active_storage/blobs}, response.location
  end

  private

  def chrome_available?
    ENV["BROWSER_PATH"].present? ||
      File.exist?("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome") ||
      File.exist?("/usr/bin/google-chrome") ||
      File.exist?("/usr/bin/chromium")
  end
end
