class AddAvatarToParticipants < ActiveRecord::Migration[7.2]
  def change
    add_column :participants, :avatar, :string, default: "fox", null: false
  end
end
