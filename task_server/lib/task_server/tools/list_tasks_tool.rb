class TaskServer::Tools::ListTasksTool < TaskServer::Tools::Base
  tool_name "list_tasks"
  tool_description "List up to 50 tasks, soonest due first. Shows open tasks unless you pass status."
  set_read_only_hint
  input_schema({
    type: "object",
    properties: {
      status: {type: "string", enum: ["open", "done", "all"], default: "open"},
      id: {type: "integer"},
      project_id: {type: "integer"},
      parent_id: {type: "integer"}
    },
    additionalProperties: false
  })

  def call(**arguments)
    @tasks_store.all(**arguments)
  end
end
