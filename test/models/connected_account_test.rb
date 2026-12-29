require "test_helper"

class ConnectedAccountTest < ActiveSupport::TestCase
  setup do
    @user = users(:one)
  end

  test "passport_accounts association" do
    @user.connected_accounts.create(provider: "passport", uid: "123456")
    assert_equal @user.passports.first.uid, "123456"
  end

  test "a user can have multiple passports" do
    assert_nothing_raised do
      @user.connected_accounts.create(provider: "passport", uid: "123456")
      @user.connected_accounts.create(provider: "passport", uid: "123457")
    end
  end

  test "a user can't have multiple passports with the same uid" do
    assert_raise do
      @user.connected_accounts.create(provider: "passport", uid: "123456")
      @user.connected_accounts.create(provider: "passport", uid: "123456")
    end
  end

  test "a user can have multiple github connected_accounts" do
    assert_nothing_raised do
      @user.connected_accounts.create!(provider: "github", uid: "123456")
      @user.connected_accounts.create!(provider: "github", uid: "123457")
    end
  end

  test "a user can have a passport and a github connected_account with the same uid" do
    assert_nothing_raised do
      @user.connected_accounts.create(provider: "github", uid: "123456")
      @user.connected_accounts.create(provider: "passport", uid: "123456")
    end
  end

  test "passport uid is upcased so it matches event check-in connect_ids" do
    account = @user.connected_accounts.create!(provider: "passport", uid: " 5780ea ")
    assert_equal "5780EA", account.uid
  end

  test "non-passport uid casing is left untouched" do
    account = @user.connected_accounts.create!(provider: "github", uid: "AbC123")
    assert_equal "AbC123", account.uid
  end

  test "claiming a passport backfills participations for existing check-ins" do
    event = events(:future_conference)
    EventCheckIn.create!(connect_id: "PASS123", event: event, checked_in_at: Time.current)

    assert_difference -> { @user.event_participations.count }, 1 do
      @user.connected_accounts.create!(provider: "passport", uid: "PASS123")
    end

    assert @user.event_participations.find_by(event: event).attendee?
  end

  test "claiming a passport does not duplicate existing participations" do
    event = events(:future_conference)
    EventCheckIn.create!(connect_id: "PASS123", event: event, checked_in_at: Time.current)
    @user.event_participations.create!(event: event, role: :speaker)

    assert_no_difference -> { @user.event_participations.count } do
      @user.connected_accounts.create!(provider: "passport", uid: "PASS123")
    end
  end

  test "backfills a missing github uid using the account's own token" do
    account = connected_accounts(:github_connected_account)
    account.update_columns(uid: nil)
    request = stub_request(:get, "https://api.github.com/user")
      .with(headers: {"Authorization" => "Bearer #{account.access_token}"})
      .to_return(status: 200, body: {id: 4242}.to_json, headers: {"Content-Type" => "application/json"})

    assert_equal :updated, account.backfill_github_uid
    assert_equal "4242", account.reload.uid
    assert_requested request
  end

  test "leaves the github uid empty when the token is revoked or missing" do
    account = connected_accounts(:github_connected_account)
    account.update_columns(uid: nil)
    stub_request(:get, "https://api.github.com/user").to_return(status: 401, body: "{}")

    assert_equal :revoked_token, account.backfill_github_uid

    account.update!(access_token: nil)

    assert_equal :missing_token, account.backfill_github_uid
    assert_nil account.reload.uid
  end

  test "backfills a missing github uid from the saved profile" do
    account = legacy_account_with_profile

    assert_equal :updated, account.backfill_github_uid_from_profile
    assert_equal "4242", account.reload.uid
  end

  test "keeps an existing github uid" do
    account = legacy_account_with_profile
    account.update_columns(uid: "1")

    assert_equal :already_set, account.backfill_github_uid_from_profile
    assert_equal "1", account.reload.uid
  end

  test "doesn't use the saved profile when the user has an email" do
    account = legacy_account_with_profile
    account.user.update_columns(email: "github_user@example.com")

    assert_equal :has_email, account.backfill_github_uid_from_profile
    assert_nil account.reload.uid
  end

  test "doesn't use a missing or incomplete saved profile" do
    account = legacy_account_with_profile(id: nil)
    assert_equal :missing_profile, account.backfill_github_uid_from_profile

    account.user.update_columns(github_metadata: {})
    assert_equal :missing_profile, account.backfill_github_uid_from_profile
    assert_nil account.reload.uid
  end

  test "doesn't use a saved profile with a different username" do
    account = legacy_account_with_profile(login: "someone_else")

    assert_equal :different_username, account.backfill_github_uid_from_profile
    assert_nil account.reload.uid
  end

  test "doesn't use a saved profile created after the user signed up" do
    account = legacy_account_with_profile(created_at: 1.day.from_now.iso8601)

    assert_equal :newer_github_account, account.backfill_github_uid_from_profile
    assert_nil account.reload.uid
  end

  test "doesn't assign a github uid that belongs to another account" do
    account = legacy_account_with_profile
    ConnectedAccount.create!(provider: "github", uid: "4242", user: @user)

    assert_equal :duplicate_uid, account.backfill_github_uid_from_profile
    assert_nil account.reload.uid
  end

  private

  def legacy_account_with_profile(profile = {})
    account = connected_accounts(:github_connected_account)
    profile = {id: 4242, login: "GitHub_User", created_at: 5.years.ago.iso8601}.merge(profile)

    account.update_columns(uid: nil)
    account.user.update_columns(email: nil, github_metadata: {profile: profile})
    account.reload
  end
end
