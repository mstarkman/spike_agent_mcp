Sequel.migration do
  change do
    create_table(:projects) do
      primary_key :id
      String :name, null: false, unique: true, collate: :nocase
      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      check Sequel.lit("length(trim(name)) > 0")
    end
  end
end
