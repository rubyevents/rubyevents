require "test_helper"

class Sessions::OmniauthControllerTest < ActionDispatch::IntegrationTest
  def setup
    OmniAuth.config.test_mode = true
    developer = connected_accounts(:developer_connected_account)
    @developer_user = developer.user
    @developer_auth = OmniAuth::AuthHash.new(developer.attributes
                                                      .slice("provider", "uid")
                                                      .merge({info: {email: developer.user.email}}))

    github = connected_accounts(:github_connected_account)
    @user = github.user
    @github_auth = OmniAuth::AuthHash.new(github.attributes
                                          .slice("provider", "uid")
                                          .merge(info: {nickname: github.user.github_handle, email: github.user.email}))
  end

  def teardown
    OmniAuth.config.test_mode = false
    OmniAuth.config.mock_auth[:github] = nil
    OmniAuth.config.mock_auth[:developer] = nil
    OmniAuth.config.before_callback_phase = nil
  end

  test "creates a new user if not exists (developer)" do
    OmniAuth.config.mock_auth[:developer] = OmniAuth::AuthHash.new(uid: "12345", info: {github_handle: "new-user", name: "New User"})

    assert_difference "User.count", 1 do
      post "/auth/developer/callback"
    end
    user = User.find_by_github_handle("new-user")
    assert_equal 1, user.connected_accounts.count
  end

  test "creates a new user if not exists (github)" do
    OmniAuth.config.add_mock(:github, uid: "12345", info: {email: "twitter@example.com", nickname: "rosa"}, credentials: {token: 1, expires_in: 100})
    assert_difference "User.count", 1 do
      post "/auth/github/callback"
    end

    assert_equal "rosa", User.last.connected_accounts.last.username
    assert_equal "rosa", User.last.github_handle

    VCR.use_cassette("sessions/omniauth_controller_test/creates_a_new_user_if_not_exists_github") do
      perform_enqueued_jobs
    end

    user = User.last
    assert_equal "https://rosa.codes", user.website
  end

  test "finds existing user if already exists (developer)" do
    OmniAuth.config.mock_auth[:developer] = @developer_auth
    assert_no_difference "User.count" do
      post "/auth/developer/callback"
    end
    assert_redirected_to root_path
  end

  test "finds existing user if already exists (github)" do
    OmniAuth.config.mock_auth[:github] = @github_auth
    assert_no_difference "User.count" do
      post "/auth/github/callback"
    end
    assert_redirected_to root_path
  end

  test "finds existing user if already exists (github) with different casing" do
    github = connected_accounts(:github_connected_account)
    @user = github.user
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(github.attributes
                                          .slice("provider", "uid")
                                          .merge({username: github.user.github_handle.upcase, info: {nickname: github.user.github_handle.upcase, email: github.user.email}}))
    assert_no_difference "User.count" do
      post "/auth/github/callback"
    end
    assert_redirected_to root_path
  end

  test "assign a passport to the existing user (github)" do
    connected_account = connected_accounts(:github_connected_account)

    OmniAuth.config.before_callback_phase = lambda do |env|
      env["omniauth.params"] = {"redirect_to" => "/", "state" => "connect_id:abcde34"}
    end

    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: :github,
      uid: connected_account.uid,
      info: {nickname: connected_account.username, email: @user.email}
    )
    assert_no_difference "User.count" do
      post "/auth/github/callback"
    end

    assert_redirected_to profile_path(@user)
  end

  test "assign redirect_to (github)" do
    connected_account = connected_accounts(:github_connected_account)

    OmniAuth.config.before_callback_phase = lambda do |env|
      env["omniauth.params"] = {"redirect_to" => "/events"}
    end

    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: :github,
      uid: connected_account.uid,
      info: {email: @user.email}
    )

    post "/auth/github/callback"

    assert_redirected_to events_path
  end

  test "full oauth flow" do
    OmniAuth.config.mock_auth[:github] = @github_auth
    OmniAuth.config.request_validation_phase = nil
    state = "connect_id:123456"

    # Start the auth request with the state
    post "/auth/github?state=#{state}"
    follow_redirect!  # goes to /auth/github/callback

    assert_redirected_to profile_path(@user)
  end

  test "finds existing user by email if already exists and creates a new connected account(github)" do
    user = users(:one)
    OmniAuth.config.add_mock(:github, uid: "12345", info: {email: user.email, nickname: "one"})
    assert user.connected_accounts.empty?
    assert_difference "ConnectedAccount.count", 1 do
      post "/auth/github/callback"
    end
    assert_equal ConnectedAccount.last.user, user
    assert_equal ConnectedAccount.last.username, "one"
    assert_redirected_to root_path
  end

  test "creates a new session for the user" do
    OmniAuth.config.mock_auth[:developer] = @developer_auth
    assert_difference "Session.count", 1 do
      post "/auth/developer/callback"
    end
  end

  test "sets a session token cookie" do
    OmniAuth.config.mock_auth[:developer] = @developer_auth
    post "/auth/developer/callback"
    assert_not_nil cookies["session_token"]
  end

  test "redirects to root_path with a success notice" do
    OmniAuth.config.mock_auth[:developer] = @developer_auth
    post "/auth/developer/callback"
    assert_redirected_to root_path
    assert_equal "Signed in successfully", flash[:notice]
  end

  test "with native state redirects to deep link with signin token and does not create a session" do
    OmniAuth.config.mock_auth[:developer] = @developer_auth

    OmniAuth.config.before_callback_phase = lambda do |env|
      env["omniauth.params"] = {"state" => "native:android"}
    end

    assert_no_difference "Session.count" do
      post "/auth/developer/callback"
    end

    assert_response :redirect
    location = response.location
    assert_match %r{\Arubyevents://auth/developer/callback\?token=}, location

    token = location.split("token=").last
    assert_equal @developer_user, User.find_signed(token, purpose: :native_signin)
  end

  test "with native state for new user creates the user but no session" do
    OmniAuth.config.mock_auth[:developer] = OmniAuth::AuthHash.new(provider: :developer, uid: "99999", info: {github_handle: "native-user", name: "Native User"})

    OmniAuth.config.before_callback_phase = lambda do |env|
      env["omniauth.params"] = {"state" => "native:android"}
    end

    assert_difference "User.count", 1 do
      assert_no_difference "Session.count" do
        post "/auth/developer/callback"
      end
    end

    assert_match %r{\Arubyevents://auth/developer/callback\?token=}, response.location
  end

  test "stores the uid for new accounts" do
    sign_in_with_github(uid: "555", nickname: "brand-new", email: "brand-new@example.com")

    account = ConnectedAccount.github.find_by!(uid: "555")
    assert_equal "brand-new", account.username
    assert_equal account.user, Session.last.user
  end

  test "a recycled username does not sign in as the previous owner" do
    account = connected_accounts(:github_connected_account)
    account.update!(username: @user.github_handle)

    assert_difference "User.count", 1 do
      sign_in_with_github(uid: "666", nickname: @user.github_handle, email: "attacker@example.com")
    end

    assert_not_equal @user, Session.last.user
    assert_nil Session.last.user.github_handle
    assert_equal @user, account.reload.user
    assert_nil account.username
  end

  test "a renamed user keeps their account and the stored username is updated" do
    account = connected_accounts(:github_connected_account)

    assert_no_difference ["User.count", "ConnectedAccount.count"] do
      sign_in_with_github(uid: account.uid, nickname: "Renamed", email: @user.email)
    end

    assert_equal @user, Session.last.user
    assert_equal "renamed", account.reload.username
  end

  test "an account without a uid is adopted when a verified email matches" do
    account = connected_accounts(:github_connected_account)
    account.update_columns(uid: nil)

    sign_in_with_github(uid: "789012", nickname: account.username, email: "new-primary@example.com",
      all_emails: [{email: @user.email, verified: true}])

    assert_equal @user, Session.last.user
    assert_equal "789012", account.reload.uid
  end

  test "an account without a uid is not adopted when only the username matches" do
    account = connected_accounts(:github_connected_account)
    account.update_columns(uid: nil)

    assert_no_difference ["User.count", "Session.count", "ConnectedAccount.count"] do
      sign_in_with_github(uid: "666", nickname: account.username, email: "attacker@example.com",
        all_emails: [{email: @user.email, verified: false}])
    end

    assert_redirected_to new_session_path
    assert_nil account.reload.uid
  end

  test "an existing user with a different email is not linked by github handle" do
    assert_no_difference ["User.count", "Session.count", "ConnectedAccount.count"] do
      sign_in_with_github(uid: "666", nickname: "one", email: "attacker@example.com")
    end

    assert_redirected_to new_session_path
  end

  test "an unclaimed speaker profile is linked by github handle" do
    speaker = User.create!(name: "Unclaimed Speaker", github_handle: "unclaimed-speaker")

    sign_in_with_github(uid: "777", nickname: "unclaimed-speaker", email: "speaker@example.com")

    assert_equal speaker, Session.last.user
  end

  test "a missing uid never matches an account without a uid" do
    connected_accounts(:github_connected_account).update_columns(uid: nil)

    assert_no_difference "Session.count" do
      sign_in_with_github(uid: nil, nickname: "someone", email: "someone@example.com")
    end

    assert_redirected_to new_session_path
  end

  private

  def sign_in_with_github(uid:, nickname:, email:, all_emails: [])
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github", uid: uid, info: {nickname: nickname, email: email}, extra: {all_emails: all_emails}
    )

    post "/auth/github/callback"
  end
end
