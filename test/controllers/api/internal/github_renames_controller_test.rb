require "test_helper"

class Api::Internal::GitHubRenamesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @original_api_key = ENV["INTERNAL_API_KEY"]
    ENV["INTERNAL_API_KEY"] = "test-key"

    users(:marco).update_columns(github_account_status: "renamed", github_account_renamed_to: "marco-new")
    users(:chael).update_columns(github_account_status: "active")
    users(:github_user).update_columns(github_account_status: "renamed", github_account_renamed_to: "not-a-speaker")
  end

  teardown do
    ENV["INTERNAL_API_KEY"] = @original_api_key
  end

  test "lists renamed accounts of speakers in speakers.yml" do
    get "/api/internal/github_renames", headers: {"Authorization" => "Bearer test-key"}

    assert_response :success
    assert_equal({"renames" => [{"from" => "marcoroth", "to" => "marco-new"}]}, response.parsed_body)
  end

  test "rejects requests without an API key" do
    get "/api/internal/github_renames"

    assert_response :unauthorized
    assert_no_match "marco", response.body
  end

  test "rejects requests with a wrong API key" do
    get "/api/internal/github_renames", headers: {"Authorization" => "Bearer wrong-key"}

    assert_response :unauthorized
    assert_no_match "marco", response.body
  end

  test "rejects every request when no API key is configured" do
    [nil, ""].each do |api_key|
      ENV["INTERNAL_API_KEY"] = api_key

      ["Bearer ", "Bearer test-key", "Token token=\"\""].each do |authorization|
        get "/api/internal/github_renames", headers: {"Authorization" => authorization}

        assert_response :unauthorized
      end
    end
  end

  test "is no longer available in the public API" do
    get "/api/v1/github_renames"

    assert_response :not_found
  end
end
