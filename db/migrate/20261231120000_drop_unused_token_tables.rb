class DropUnusedTokenTables < ActiveRecord::Migration[8.2]
  def change
    drop_table :email_verification_tokens do |t|
      t.references :user, null: false, foreign_key: true, type: :integer
    end

    drop_table :password_reset_tokens do |t|
      t.references :user, null: false, foreign_key: true, type: :integer
    end
  end
end
