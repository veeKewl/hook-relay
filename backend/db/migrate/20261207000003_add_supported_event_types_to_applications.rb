class AddSupportedEventTypesToApplications < ActiveRecord::Migration[8.1]
  def change
    add_column :applications, :supported_event_types, :text, array: true
  end
end
