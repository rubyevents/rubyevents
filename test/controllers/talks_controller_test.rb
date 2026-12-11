require "test_helper"

class TalksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @talk = talks(:one)
    @event = events(:rails_world_2023)
    @talk.update(event: @event)
  end

  test "should get index" do
    get talks_url
    assert_response :success
  end

  test "should get index with search results" do
    get talks_url(s: "rails")
    assert_response :success
    assert_select "h1", /Talks/i
    assert_select "h1", /search results for "rails"/i
  end

  test "should get index with topic" do
    get talks_url(topic: "activerecord")
    assert_response :success
    assert assigns(:talks).size.positive?
    assert assigns(:talks).all? { |talk| talk.topics.map(&:slug).include?("activerecord") }
  end

  test "should get index with event" do
    get talks_url(event: "rails-world-2023")
    assert_response :success
    assert assigns(:talks).size.positive?
    assert assigns(:talks).all? { |talk| talk.event.slug == "rails-world-2023" }
  end

  test "should get index with speaker" do
    get talks_url(speaker: "yaroslav-shmarov")
    assert_response :success
    assert assigns(:talks).size.positive?
    assert assigns(:talks).all? { |talk| talk.speakers.map(&:slug).include?("yaroslav-shmarov") }
  end

  test "should show talk" do
    get talk_url(@talk)
    assert_select "div", /#{@talk.title}/
    assert_select "div", /#{@talk.event.name}/
    assert_select "div", /#{@talk.speakers.first.name}/
    assert_response :success
  end

  test "says held on for a past talk" do
    @talk.update!(date: 1.week.ago.to_date)
    get talk_url(@talk)
    assert_select "#about span", /Held on/
    assert_select "#about span", text: /Takes place on/, count: 0
  end

  test "says takes place on for an upcoming talk" do
    @talk.update!(date: 1.week.from_now.to_date)
    get talk_url(@talk)
    assert_select "#about span", /Takes place on/
    assert_select "#about span", text: /Held on/, count: 0
  end

  test "shows a language switcher when a talk has transcripts in multiple languages" do
    @talk.talk_transcripts.create!(
      language: "ja",
      raw_transcript: Talk::Transcript::CueList.new(cues: [Talk::Transcript::Cue.new(start_time: "00:00:01.000", end_time: "00:00:02.000", text: "こんにちは")])
    )

    get talk_url(@talk)

    assert_response :success
    assert_select "button[data-language=?]", "en", text: "English"
    assert_select "button[data-language=?]", "ja", text: "Japanese"
  end

  test "renders the theater mode toggle for a playable talk" do
    get talk_url(@talk)

    assert_response :success
    assert_select "[data-theater-target=button]"
    assert_select "[data-controller~=theater-mode][data-theater-mode-available-value=true]"
  end

  test "does not render the theater mode toggle when the talk has no video" do
    @talk.update(video_provider: :not_recorded)

    get talk_url(@talk)

    assert_response :success
    assert_select "[data-theater-target=button]", false
    assert_select "[data-controller~=theater-mode][data-theater-mode-available-value=false]"
  end

  test "should redirect to talks for wrong slugs" do
    get talk_url("wrong-slug")
    assert_response :moved_permanently
    assert_redirected_to talks_path
  end

  test "should redirect to correct talk slug when accessed via alias" do
    @talk.aliases.create!(name: "Old Title", slug: "old-talk-slug")

    get talk_url("old-talk-slug")
    assert_response :moved_permanently
    assert_redirected_to talk_path(@talk)
  end

  test "should show topics" do
    # to remove when we remove the poor man FF for the topics
    @user = users(:admin)
    sign_in_as @user

    get talk_url(@talk)
    assert_select "a .badge", count: 1, text: "#activerecord"
    assert_select "a .badge", count: 0, text: "#rejected"
  end

  test "shows a favorite link to sign in for a signed out visitor" do
    get talk_url(@talk)

    assert_select ".talk-layout-rail a[href^='#{new_session_path}']", text: /Favorite/
  end

  test "shows a favorite button for a speaker the user has not favorited" do
    sign_in_as users(:admin)
    speaker = @talk.speakers.first

    get talk_url(@talk)

    assert_select ".talk-layout-rail form[action='#{favorite_users_path}'] input[name='favorite_user[favorite_user_id]'][value='#{speaker.id}']"
  end

  test "shows the favorite rubyist status for a favorited speaker" do
    user = users(:admin)
    speaker = @talk.speakers.first
    favorite_user = FavoriteUser.create!(user: user, favorite_user: speaker)
    sign_in_as user

    get talk_url(@talk)

    assert_select ".talk-layout-rail form[action='#{favorite_user_path(favorite_user)}'] button", text: /Favorite Rubyist/
  end

  test "shows chapters and marks the progress bar for a talk with chapters" do
    @talk.update_columns(video_provider: "youtube", duration_in_seconds: 1800)
    Talk::Chapter.replace_for!(@talk, [{start_seconds: 0, title: "Intro"}, {start_seconds: 300, title: "Main part"}, {start_seconds: 1200, title: "Q&A"}], source: :description)

    get talk_url(@talk)

    assert_select "#chapters [data-chapters-target=chapter]", count: 3
    assert_select "#chapters [data-chapters-time-param='300']", text: /Main part/
    assert_select ".custom-player-chapter-gap", count: 2
  end

  test "should get index as JSON" do
    get talks_url(format: :json)
    assert_response :success

    json_response = JSON.parse(response.body)
    talk = Talk.watchable.order(date: :desc).first

    assert_equal talk.slug, json_response["talks"].first["slug"]
  end

  test "should get index as JSON with a custom per_page" do
    assert Talk.watchable.count > 2
    get talks_url(format: :json, limit: 2)
    assert_response :success

    json_response = JSON.parse(response.body)

    assert_equal 2, json_response["talks"].size
  end

  test "should get show as JSON" do
    get talk_url(@talk, format: :json)
    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal @talk.slug, json_response["talk"]["slug"]
  end

  test "should get index with created_after" do
    talk = Talk.create!(title: "test", description: "test", date: "2023-01-01", created_at: "2023-01-01", video_provider: "youtube", static_id: "test-created-after-2023")
    talk_2 = Talk.create!(title: "test 2", description: "test", date: "2025-01-01", created_at: "2025-01-01", video_provider: "youtube", static_id: "test-created-after-2025")

    get talks_url(created_after: "2024-01-01")
    assert_response :success
    assert assigns(:talks).size.positive?
    refute assigns(:talks).ids.include?(talk.id)
    assert assigns(:talks).ids.include?(talk_2.id)
    assert assigns(:talks).all? { |talk| talk.created_at >= Date.parse("2024-01-01") }
  end

  test "should get index with invalid created_after" do
    get talks_url(created_after: "wrong-date")
    assert_response :success
    assert assigns(:talks).size.positive?
  end
end
