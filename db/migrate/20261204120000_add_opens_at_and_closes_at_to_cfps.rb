class AddOpensAtAndClosesAtToCFPs < ActiveRecord::Migration[8.2]
  def change
    add_column :cfps, :opens_at, :datetime
    add_column :cfps, :closes_at, :datetime
    add_column :cfps, :utc_offset, :string
  end
end
