class Recurring::GitHubAccountCheckJob < ApplicationJob
  include ActiveJob::Continuable

  queue_as :low

  retry_on ApplicationClient::Error, *ApplicationClient::NET_HTTP_ERRORS, attempts: 5, wait: :polynomially_longer

  def perform
    return if ENV["SEED_SMOKE_TEST"]

    step(:check_accounts) do |step|
      User.with_github.includes(:connected_accounts).find_in_batches(batch_size: GitHub::AccountsClient::LOGINS_PER_QUERY, start: step.cursor) do |users|
        check(users)
        step.advance! from: users.last.id
      end
    end
  end

  private

  def check(users)
    accounts = client.find_by_logins(users.map(&:github_handle))

    users.each do |user|
      login = user.github_handle.downcase
      next unless accounts.key?(login)

      result = User::GitHubAccountCheck.new(user, account: accounts[login], client: client)
      log_change(user, result)

      user.update_columns(github_account_status: result.status, github_account_checked_at: Time.current)
    end
  end

  def log_change(user, result)
    return if user.github_account_status == result.status
    return unless User::FLAGGED_GITHUB_ACCOUNT_STATUSES.include?(result.status)

    details = " (now #{result.current_login})" if result.current_login
    Rails.logger.info("[GitHubAccountCheckJob] User ##{user.id} (#{user.github_handle}): #{result.status}#{details}")
  end

  def client
    @client ||= GitHub::AccountsClient.new
  end
end
