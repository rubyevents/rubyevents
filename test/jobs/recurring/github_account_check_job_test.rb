require "test_helper"

class Recurring::GitHubAccountCheckJobTest < ActiveJob::TestCase
  setup do
    @user = users(:github_user)
    @connected_account = connected_accounts(:github_connected_account)
    User.where.not(id: @user.id).update_all(github_handle: nil)
  end

  test "marks a handle with the stored uid as active" do
    stub_handle(id: @connected_account.uid)

    assert_status "active"
    assert_not_nil @user.github_account_checked_at
  end

  test "marks a handle that belongs to another account as mismatch" do
    stub_handle(id: 999)

    assert_status "mismatch"
  end

  test "marks a missing handle as renamed when the account still exists" do
    stub_missing_handle
    stub_request(:get, "https://api.github.com/user/#{@connected_account.uid}")
      .to_return(status: 200, body: {id: @connected_account.uid, login: "new-name", created_at: "2011-01-25T18:44:36Z"}.to_json)

    assert_status "renamed"
    assert_equal "new-name", @user.github_account_renamed_to
  end

  test "marks a missing handle as missing when the account is gone" do
    stub_missing_handle
    stub_request(:get, "https://api.github.com/user/#{@connected_account.uid}").to_return(status: 404, body: "{}")

    assert_status "missing"
  end

  test "compares with the id from the github metadata when there is no uid" do
    @connected_account.destroy!
    @user.update_columns(github_metadata: {"profile" => {"login" => "github-user", "id" => 5}})
    stub_handle(id: 5)

    assert_status "active"

    stub_handle(id: 6)

    assert_status "mismatch"
  end

  test "ignores github metadata that was fetched for another handle" do
    @connected_account.destroy!
    @user.update_columns(github_metadata: {"profile" => {"login" => "old-handle", "id" => 5}})
    stub_handle(id: 6)

    assert_status "unverified"
  end

  test "marks an account created after the sign-up as mismatch when there is no uid" do
    @connected_account.update_columns(uid: nil, created_at: Time.zone.local(2026, 1, 1))
    stub_handle(id: 5, created_at: "2026-02-01T00:00:00Z")

    assert_status "mismatch"

    stub_handle(id: 5, created_at: "2025-02-01T00:00:00Z")

    assert_status "unverified"
  end

  test "keeps the previous status when the lookup failed" do
    @user.update_columns(github_account_status: "active")
    stub_graphql(data: {account0: nil}, errors: [{type: "SERVICE_UNAVAILABLE", path: ["account0"]}])

    assert_status "active"
    assert_nil @user.github_account_checked_at
  end

  test "only changes the status and the time of the check" do
    stub_handle(id: 999)

    assert_no_changes -> { @user.reload.attributes.reject { |name, _value| name.start_with?("github_account_") } } do
      Recurring::GitHubAccountCheckJob.perform_now
    end
  end

  test "remembers the id of an account without a uid to detect a rename later" do
    @connected_account.destroy!
    stub_handle(id: 5)

    assert_status "unverified"
    assert_status "active"

    stub_missing_handle
    stub_request(:get, "https://api.github.com/user/5")
      .to_return(status: 200, body: {id: 5, login: "new-name", created_at: "2011-01-25T18:44:36Z"}.to_json)

    assert_status "renamed"

    @user.update_columns(github_handle: "new-name")
    stub_handle(id: 5)

    assert_status "active"
    assert_nil @user.github_account_renamed_to
  end

  test "forgets the remembered id when the handle was changed" do
    @connected_account.destroy!
    @user.update_columns(github_account_id: "5", github_account_login: "old-handle")
    stub_handle(id: 6)

    assert_status "unverified"
    assert_equal "6", @user.github_account_id
  end

  private

  def assert_status(status)
    Recurring::GitHubAccountCheckJob.perform_now

    assert_equal status, @user.reload.github_account_status
  end

  def stub_handle(id:, created_at: "2011-01-25T18:44:36Z")
    stub_graphql(data: {account0: {login: @user.github_handle, databaseId: id.to_i, createdAt: created_at}})
  end

  def stub_missing_handle
    stub_graphql(data: {account0: nil}, errors: [{type: "NOT_FOUND", path: ["account0"]}])
  end

  def stub_graphql(body)
    stub_request(:post, "https://api.github.com/graphql").to_return(status: 200, body: body.to_json)
  end
end
