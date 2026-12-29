class AddGitHubAccountDetailsToUsers < ActiveRecord::Migration[8.2]
  def change
    add_column :users, :github_account_id, :string
    add_column :users, :github_account_login, :string
    add_column :users, :github_account_renamed_to, :string
  end
end
