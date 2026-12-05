class AddOpenAtAndCloseAtToCFPs < ActiveRecord::Migration[8.2]
  def change
    add_column :cfps, :open_at, :datetime
    add_column :cfps, :close_at, :datetime
    add_column :cfps, :time_zone, :string
  end
end
