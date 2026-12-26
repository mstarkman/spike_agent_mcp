class TaskServer::Tools::CreateTaskTool < TaskServer::Tools::Base
  tool_name "create_task"
  tool_description "Create a task. Pass parent_id to make it a subtask, which puts it in its parent's project."
  set_additive_hint
  input_schema({
    type: "object",
    required: ["title"],
    properties: {
      title: {type: "string"},
      due_on: {type: "string", description: "YYYY-MM-DD"},
      project_id: {type: "integer"},
      parent_id: {type: "integer"}
    },
    additionalProperties: false
  })

  def call(**arguments)
    @projects_store.find(id: arguments[:project_id]) if arguments[:project_id]
    @tasks_store.find(id: arguments[:parent_id]) if arguments[:parent_id]

    @tasks_store.create(**arguments)
  end
end
