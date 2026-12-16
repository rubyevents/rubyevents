class CreateDataChanges < ActiveRecord::Migration[8.2]
  def change
    create_table :data_commits do |t|
      t.string :sha, null: false
      t.string :author
      t.string :subject, null: false
      t.datetime :committed_at, null: false
      t.datetime :live_at

      t.timestamps
    end

    add_index :data_commits, :sha, unique: true
    add_index :data_commits, :live_at

    create_table :data_changes do |t|
      t.references :data_commit, null: false, foreign_key: true
      t.string :record_type, null: false
      t.string :record_key, null: false
      t.string :current_key, null: false
      t.string :action, null: false
      t.string :field
      t.json :previous_value
      t.json :new_value

      t.timestamps
    end

    add_index :data_changes, [:record_type, :current_key]
  end
end
