require "test_helper"

class AvoUserGitHubAccountStatusTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as(users(:admin))
    users(:one).update_columns(github_account_status: "mismatch", github_account_checked_at: Time.current)
  end

  test "filters users by github account status" do
    filters = Avo::Filters::BaseFilter.encode_filters({"Avo::Filters::GitHubAccountStatus" => {"mismatch" => true}})

    get "/admin/resources/users", params: {encoded_filters: filters}

    assert_response :success
    assert_includes response.body, users(:one).email
    assert_not_includes response.body, users(:two).email
  end

  test "shows the github account status" do
    get "/admin/resources/users/#{users(:one).slug}"

    assert_response :success
    assert_includes response.body, "mismatch"
  end
end
