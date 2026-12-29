# Resolves an OAuth callback to a ConnectedAccount using the provider's immutable uid.
#
# Usernames can be renamed and re-registered by someone else, so a matching username
# only grants access to an existing user when a verified email matches as well.
#
class ConnectedAccount::SignIn
  class UnverifiedOwnership < StandardError; end

  def initialize(provider:, uid:, username: nil, name: nil, email: nil, verified_emails: [], access_token: nil)
    @provider = provider.to_s
    @uid = uid.to_s.strip
    @username = username&.strip&.downcase
    @handle = username
    @name = name
    @email = email
    @verified_emails = [email, *verified_emails].compact_blank.map { |value| value.strip.downcase }
    @access_token = access_token
  end

  def connected_account
    raise UnverifiedOwnership, "missing uid" if uid.blank?

    ConnectedAccount.transaction do
      account = ConnectedAccount.find_by(provider: provider, uid: uid) || legacy_account || new_account

      release_username_from_others(account)
      account.username = username if username.present?
      account.save!
      account
    end
  end

  private

  attr_reader :provider, :uid, :username, :handle, :name, :email, :verified_emails, :access_token

  def legacy_account
    return if username.blank?

    account = ConnectedAccount.find_by(provider: provider, uid: [nil, ""], username: username)
    return if account.nil?

    raise UnverifiedOwnership, "legacy account" unless owned_by_caller?(account.user)

    account.uid = uid
    account
  end

  def new_account
    ConnectedAccount.new(provider: provider, uid: uid, access_token: access_token, user: claimable_user || new_user)
  end

  def claimable_user
    return if handle_holder.nil?
    return handle_holder if developer?
    return if handle_holder.connected_accounts.github.exists?
    return handle_holder if handle_holder.email.blank? || owned_by_caller?(handle_holder)

    raise UnverifiedOwnership, "existing user"
  end

  def new_user
    User.new(
      github_handle: handle_holder ? nil : handle,
      name: name.presence || (handle if handle_holder),
      email: email,
      password: SecureRandom.base58,
      verified: true
    )
  end

  def handle_holder
    @handle_holder ||= User.find_by_github_handle(handle)
  end

  def owned_by_caller?(user)
    developer? || (user.email.present? && verified_emails.include?(user.email.downcase))
  end

  def release_username_from_others(account)
    return if username.blank?

    ConnectedAccount.where(provider: provider, username: username).where.not(id: account.id).update_all(username: nil, updated_at: Time.current)
  end

  def developer?
    provider == "developer"
  end
end
