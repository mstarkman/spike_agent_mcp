Sequel.migration do
  change do
    create_table(:tasks) do
      primary_key :id
      foreign_key :project_id, :projects
      foreign_key :parent_id, :tasks
      String :title, null: false
      String :due_on
      DateTime :completed_at
      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      check Sequel.lit("length(trim(title)) > 0")
      check Sequel.lit("due_on IS date(due_on)")
    end
  end
end
