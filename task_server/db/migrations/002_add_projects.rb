Sequel.migration do
  up do
    create_table(:projects) do
      primary_key :id
      String :name, null: false, unique: true, collate: :nocase
      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      check Sequel.lit("length(trim(name)) > 0")
    end

    alter_table(:tasks) do
      add_foreign_key :project_id, :projects
      add_foreign_key :parent_id, :tasks
    end
  end

  # Plain SQL, because Sequel's drop_column rebuilds the table and loses its checks.
  down do
    run "ALTER TABLE tasks DROP COLUMN parent_id"
    run "ALTER TABLE tasks DROP COLUMN project_id"
    drop_table(:projects)
  end
end
