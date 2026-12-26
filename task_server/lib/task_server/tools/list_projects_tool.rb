class TaskServer::Tools::ListProjectsTool < TaskServer::Tools::Base
  tool_name "list_projects"
  tool_description "List up to 50 projects with their ids and names."
  set_read_only_hint
  input_schema({
    type: "object",
    additionalProperties: false
  })

  def call(**arguments)
    @projects_store.all
  end
end
