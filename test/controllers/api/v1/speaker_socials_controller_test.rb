require "test_helper"

class Api::V1::SpeakerSocialsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:marco)
    @user.connected_accounts.create!(provider: "github", uid: "1", username: "marcoroth")
    @user.update_columns(twitter: "marcoroth_", bsky: "marcoroth.dev")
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

  private

  def speakers
    get "/api/v1/speaker_socials"

    assert_response :success
    response.parsed_body["speakers"]
  end
end
