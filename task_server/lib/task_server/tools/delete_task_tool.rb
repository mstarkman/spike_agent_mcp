class TaskServer::Tools::DeleteTaskTool < TaskServer::Tools::Base
  tool_name "delete_task"
  tool_description "Permanently delete one task by id. Can't be undone. A task with subtasks can't be deleted until they are."
  set_destructive_hint
  input_schema({
    type: "object",
    required: ["id"],
    properties: {id: {type: "integer"}},
    additionalProperties: false
  })

  def call(**arguments)
    @tasks_store.delete(id: arguments[:id])
  end
end
