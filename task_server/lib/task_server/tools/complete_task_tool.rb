class TaskServer::Tools::CompleteTaskTool < TaskServer::Tools::Base
  tool_name "complete_task"
  tool_description "Mark a task done by id. Safe to call twice."
  set_destructive_hint
  input_schema({
    type: "object",
    required: ["id"],
    properties: {id: {type: "integer"}},
    additionalProperties: false
  })

  def call(**arguments)
    @tasks_store.complete(id: arguments[:id])
  end
end
