class TaskServer::Tools::ClearTestDataTool < TaskServer::Tools::Base
  tool_name "clear_test_data"
  tool_description "Delete every project and task in the test database."
  set_read_only_hint
  set_destructive_hint
  input_schema({
    type: "object",
    additionalProperties: false
  })

  # Tasks go first because they point at projects.
  def call(**arguments)
    @tasks_store.clear
    @projects_store.clear

    "Cleared."
  end
end
