require "test_helper"

class Api::Internal::SpeakerSocialsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @original_api_key = ENV["INTERNAL_API_KEY"]
    ENV["INTERNAL_API_KEY"] = "test-key"

    @user = users(:marco)
    @user.connected_accounts.create!(provider: "github", uid: "1", username: "marcoroth")
    @user.update_columns(twitter: "marcoroth_", bsky: "marcoroth.dev")
  end

  teardown do
    ENV["INTERNAL_API_KEY"] = @original_api_key
  end

  test "lists the socials of speakers who signed in with GitHub" do
    speaker = speakers.sole

    assert_equal "marcoroth", speaker["github"]
    assert_equal "marcoroth_", speaker["twitter"]
    assert_equal "marcoroth.dev", speaker["bluesky"]
    assert_equal %w[github twitter mastodon bluesky linkedin website speakerdeck], speaker.keys
  end

  test "leaves out speakers who never signed in" do
    @user.connected_accounts.destroy_all

    assert_empty speakers
  end

  test "leaves out suspicious users" do
    @user.update_columns(suspicion_marked_at: Time.current)

    assert_empty speakers
  end

  test "leaves out handles that belong to a different GitHub account" do
    @user.update_columns(github_account_status: "mismatch")

    assert_empty speakers
  end

  test "rejects requests without an API key" do
    get "/api/internal/speaker_socials"

    assert_response :unauthorized
    assert_no_match "marcoroth", response.body
  end

  private

  def speakers
    get "/api/internal/speaker_socials", headers: {"Authorization" => "Bearer test-key"}

    assert_response :success
    response.parsed_body["speakers"]
  end
end
