# One change to a record in data/. `record_key` is the record's key at that commit, `current_key` follows its renames.
#
# == Schema Information
#
# Table name: data_changes
# Database name: primary
#
#  id             :integer          not null, primary key
#  action         :string           not null
#  current_key    :string           not null, indexed => [record_type]
#  field          :string
#  new_value      :json
#  previous_value :json
#  record_key     :string           not null
#  record_type    :string           not null, indexed => [current_key]
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  data_commit_id :integer          not null, indexed
#
# Indexes
#
#  index_data_changes_on_data_commit_id               (data_commit_id)
#  index_data_changes_on_record_type_and_current_key  (record_type,current_key)
#
# Foreign Keys
#
#  data_commit_id  (data_commit_id => data_commits.id)
#
class DataChange < ApplicationRecord
  belongs_to :data_commit

  enum :action, %w[added updated renamed removed].index_by(&:itself)

  scope :live, -> { joins(:data_commit).merge(DataCommit.live) }
  scope :for_record, ->(model, key) { where(record_type: model.name, current_key: key) }
  scope :chronological, -> { order(:id) }

  delegate :sha, :committed_at, :live_at, :pr_number, to: :data_commit

  def url_paths
    DataChange::UrlPaths.new(self).to_a
  end
end
