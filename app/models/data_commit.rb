# A commit that changed records in data/. `live_at` is when its changes went live on the site, and nil for the history
# from before the first import.
#
# == Schema Information
#
# Table name: data_commits
# Database name: primary
#
#  id           :integer          not null, primary key
#  author       :string
#  committed_at :datetime         not null
#  live_at      :datetime         indexed
#  sha          :string           not null, uniquely indexed
#  subject      :string           not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#
# Indexes
#
#  index_data_commits_on_live_at  (live_at)
#  index_data_commits_on_sha      (sha) UNIQUE
#
class DataCommit < ApplicationRecord
  has_many :data_changes, dependent: :destroy

  validates :sha, presence: true, uniqueness: true

  scope :live, -> { where.not(live_at: nil) }

  def pr_number
    subject[/\(#(\d+)\)\z/, 1]&.to_i
  end

  def url_paths
    data_changes.flat_map(&:url_paths).uniq
  end
end
