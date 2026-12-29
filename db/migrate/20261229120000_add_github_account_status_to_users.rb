class AddGitHubAccountStatusToUsers < ActiveRecord::Migration[8.2]
  def change
    add_column :users, :github_account_status, :string
    add_column :users, :github_account_checked_at, :datetime
    add_index :users, :github_account_status
  end
end
