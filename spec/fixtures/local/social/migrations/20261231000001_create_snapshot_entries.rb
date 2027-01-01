# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:entries) do
      String :content, text: true, null: false
      String :tags, text: true, null: false, unique: true
    end
  end
end
