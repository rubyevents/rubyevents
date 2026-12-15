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

  test "og_image regenerates a stale card instead of serving it" do
    attach_wrapped_card(:wrapped_card_horizontal, contents: "2025 card")
    stale_key = @user.wrapped_card_horizontal.blob.key
    generator = stub_generator_to_attach(:wrapped_card_horizontal)

    User::WrappedScreenshotGenerator.stub(:new, generator) do
      get og_image_profile_wrapped_index_path(profile_slug: @user.slug)
    end

    assert_response :redirect
    @user.reload
    assert @user.wrapped_card_horizontal_current?
    assert_not_equal stale_key, @user.wrapped_card_horizontal.blob.key
    assert_includes response.location, "regenerated-wrapped_card_horizontal.png"
  end

  test "og_image serves the existing card when it is current" do
    attach_wrapped_card(:wrapped_card_horizontal, contents: "current card", metadata: current_wrapped_metadata)
    key = @user.wrapped_card_horizontal.blob.key
    generator = Object.new
    generator.define_singleton_method(:save_to_storage) { raise "should not regenerate a current card" }

    User::WrappedScreenshotGenerator.stub(:new, generator) do
      get og_image_profile_wrapped_index_path(profile_slug: @user.slug)
    end

    assert_response :redirect
    assert_equal key, @user.reload.wrapped_card_horizontal.blob.key
  end

  test "generate_card regenerates a stale card instead of downloading it" do
    attach_wrapped_card(:wrapped_card, contents: "2025 card")
    stale_key = @user.wrapped_card.blob.key
    generator = stub_generator_to_attach(:wrapped_card)

    User::WrappedScreenshotGenerator.stub(:new, generator) do
      post generate_card_profile_wrapped_index_path(profile_slug: @user.slug, orientation: :vertical)
    end

    assert_response :redirect
    @user.reload
    assert @user.wrapped_card_current?
    assert_not_equal stale_key, @user.wrapped_card.blob.key
    assert_includes response.location, "regenerated-wrapped_card.png"
  end

  test "regenerate_card reports failure when stale cards are still in place" do
    attach_wrapped_card(:wrapped_card, contents: "2025 card")
    attach_wrapped_card(:wrapped_card_horizontal, contents: "2025 card")

    User::WrappedScreenshotGenerator.stub(:generate_all, nil) do
      post regenerate_card_profile_wrapped_index_path(profile_slug: @user.slug)
    end

    assert_redirected_to profile_wrapped_index_path(profile_slug: @user.slug)
    assert_equal "Failed to regenerate your Wrapped cards. Please try again.", flash[:alert]
  end

  test "regenerate_card reports success when both cards are current" do
    attach_wrapped_card(:wrapped_card, contents: "2025 card")
    attach_wrapped_card(:wrapped_card_horizontal, contents: "2025 card")

    regenerate_both = lambda do |user|
      [:wrapped_card, :wrapped_card_horizontal].each do |attachment_name|
        user.public_send(attachment_name).attach(
          io: StringIO.new("regenerated card"),
          filename: "regenerated-#{attachment_name}.png",
          content_type: "image/png",
          metadata: {wrapped_year: Wrapped.current.year, generated_at: Time.current.iso8601}
        )
      end
    end

    User::WrappedScreenshotGenerator.stub(:generate_all, regenerate_both) do
      post regenerate_card_profile_wrapped_index_path(profile_slug: @user.slug)
    end

    assert_redirected_to profile_wrapped_index_path(profile_slug: @user.slug)
    assert_equal "Your Wrapped cards have been regenerated.", flash[:notice]
    assert @user.reload.wrapped_cards_current?
  end

  private

  def current_wrapped_metadata
    {wrapped_year: Wrapped.current.year, generated_at: Time.current.iso8601}
  end

  def attach_wrapped_card(attachment_name, contents:, metadata: nil)
    attributes = {
      io: StringIO.new(contents),
      filename: "#{attachment_name}.png",
      content_type: "image/png"
    }
    attributes[:metadata] = metadata if metadata

    @user.public_send(attachment_name).attach(**attributes)
  end

  def stub_generator_to_attach(attachment_name)
    user = @user
    generator = Object.new
    generator.define_singleton_method(:save_to_storage) do
      user.public_send(attachment_name).attach(
        io: StringIO.new("regenerated card"),
        filename: "regenerated-#{attachment_name}.png",
        content_type: "image/png",
        metadata: {wrapped_year: Wrapped.current.year, generated_at: Time.current.iso8601}
      )
    end
    generator
  end

  def chrome_available?
    ENV["BROWSER_PATH"].present? ||
      File.exist?("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome") ||
      File.exist?("/usr/bin/google-chrome") ||
      File.exist?("/usr/bin/chromium")
  end
end
