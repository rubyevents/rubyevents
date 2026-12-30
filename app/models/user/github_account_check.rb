# Compares the GitHub account behind a user's handle with the GitHub ID stored for that user.
#
class User::GitHubAccountCheck
  attr_reader :user, :account, :client

  def initialize(user, account:, client: GitHub::AccountsClient.new)
    @user = user
    @account = account
    @client = client
  end

  def status
    @status ||= account ? status_for_existing_handle : status_for_missing_handle
  end

  def renamed_to
    renamed_account&.login
  end

  def attributes
    details = {github_account_status: status, github_account_renamed_to: renamed_to, github_account_checked_at: Time.current}
    details.update(github_account_id: account.id, github_account_login: account.login) if status.in?(%w[active unverified])
    details
  end

  private

  def status_for_existing_handle
    return "mismatch" if created_after_sign_up?
    return "unverified" if known_ids.empty?

    known_ids.include?(account.id) ? "active" : "mismatch"
  end

  def status_for_missing_handle
    renamed_account ? "renamed" : "missing"
  end

  def renamed_account
    return if account

    @renamed_account ||= known_ids.lazy.filter_map { |id| client.find_by_id(id) }.first
  end

  def known_ids
    @known_ids ||= connected_ids.presence || [remembered_id || metadata_id].compact
  end

  def connected_ids
    github_accounts.filter_map { |connected_account| connected_account.uid.presence }
  end

  def remembered_id
    logins = [user.github_account_login, user.github_account_renamed_to].compact

    user.github_account_id if logins.any? { |login| login.casecmp?(user.github_handle) }
  end

  def metadata_id
    profile = user.github_metadata["profile"]
    return unless profile && profile["login"].to_s.casecmp?(user.github_handle)

    profile["id"]&.to_s
  end

  def created_after_sign_up?
    return false if connected_ids.any? || github_accounts.empty?

    account.created_at > github_accounts.map(&:created_at).min
  end

  def github_accounts
    @github_accounts ||= user.connected_accounts.select(&:github?)
  end
end
