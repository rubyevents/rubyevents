class AddLookupIndexesToUsers < ActiveRecord::Migration[8.2]
  def change
    add_index :users, :slug, name: "index_users_on_slug_for_lookup"
    add_index :users, "lower(github_handle)", name: "index_users_on_lower_github_handle_for_lookup"
  end
end
