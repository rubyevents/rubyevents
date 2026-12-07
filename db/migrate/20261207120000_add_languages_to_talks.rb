class AddLanguagesToTalks < ActiveRecord::Migration[8.2]
  def up
    add_column :talks, :languages, :json, default: [], null: false

    execute "UPDATE talks SET languages = json_array(language) WHERE language IS NOT NULL AND language != ''"
  end

  def down
    remove_column :talks, :languages
  end
end
