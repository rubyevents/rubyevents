# rubocop:disable Layout/LineLength
# == Schema Information
#
# Table name: connected_accounts
# Database name: primary
#
#  id           :integer          not null, primary key
#  access_token :string
#  expires_at   :datetime
#  provider     :string           uniquely indexed => [uid], uniquely indexed => [username]
#  uid          :string           uniquely indexed => [provider]
#  username     :string           uniquely indexed => [provider]
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  user_id      :integer          not null, indexed
#
# Indexes
#
#  index_connected_accounts_on_provider_and_uid       (provider,uid) UNIQUE
#  index_connected_accounts_on_provider_and_username  (provider,username) UNIQUE
#  index_connected_accounts_on_user_id                (user_id)
#
# Foreign Keys
#
#  user_id  (user_id => users.id)
#
# rubocop:enable Layout/LineLength
class ConnectedAccount < ApplicationRecord
  belongs_to :user

  encrypts :access_token

  normalizes :username, with: ->(value) { value.strip.downcase }
  normalizes :uid, with: ->(value) { value.strip }

  enum :provider, ["developer", "github", "passport"].index_by(&:itself)

  before_validation :upcase_passport_uid
  after_create_commit :backfill_event_participations, if: :passport?

  def backfill_github_uid
    return :already_set if uid.present?
    return :missing_token if access_token.blank?

    github_id = GitHub::UserClient.new(token: access_token).current.id
    return :missing_id if github_id.blank?

    update!(uid: github_id.to_s)
    :updated
  rescue ApplicationClient::Unauthorized
    :revoked_token
  rescue ActiveRecord::RecordNotUnique
    :duplicate_uid
  rescue ApplicationClient::Error, *ApplicationClient::NET_HTTP_ERRORS
    :request_failed
  end

  def backfill_github_uid_from_profile
    return :already_set if uid.present?
    return :has_email if user.email.present?

    profile = user.github_metadata["profile"]
    return :missing_profile if profile.blank? || profile["id"].blank? || profile["created_at"].blank?
    return :different_username unless username.present? && profile["login"].to_s.casecmp?(username)
    return :newer_github_account unless Time.zone.parse(profile["created_at"]) < created_at

    update!(uid: profile["id"].to_s)
    :updated
  rescue ActiveRecord::RecordNotUnique
    :duplicate_uid
  end

  private

  def upcase_passport_uid
    self.uid = uid.upcase if passport? && uid.present?
  end

  def backfill_event_participations
    EventCheckIn.where(connect_id: uid).find_each(&:ensure_event_participation)
  end
end
