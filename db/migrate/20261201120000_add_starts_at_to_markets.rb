class AddStartsAtToMarkets < ActiveRecord::Migration[8.1]
  def change
    add_column :markets, :starts_at, :decimal, precision: 6, scale: 2, null: false, default: 0
  end
end
