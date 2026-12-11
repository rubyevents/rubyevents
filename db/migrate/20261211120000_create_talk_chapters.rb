class CreateTalkChapters < ActiveRecord::Migration[8.2]
  def change
    create_table :talk_chapters do |t|
      t.references :talk, null: false, foreign_key: true
      t.integer :start_seconds, null: false
      t.string :title, null: false
      t.string :source, null: false, default: "ai"

      t.timestamps
    end

    add_index :talk_chapters, [:talk_id, :start_seconds], unique: true
  end
end
