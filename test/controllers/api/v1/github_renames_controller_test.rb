require "test_helper"

class Api::V1::GitHubRenamesControllerTest < ActionDispatch::IntegrationTest
  test "lists renamed accounts of speakers in speakers.yml" do
    users(:marco).update_columns(github_account_status: "renamed", github_account_renamed_to: "marco-new")
    users(:chael).update_columns(github_account_status: "active")
    users(:github_user).update_columns(github_account_status: "renamed", github_account_renamed_to: "not-a-speaker")

    get "/api/v1/github_renames"

    assert_response :success
    assert_equal({"renames" => [{"from" => "marcoroth", "to" => "marco-new"}]}, response.parsed_body)
  end
end
