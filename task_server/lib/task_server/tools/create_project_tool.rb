class TaskServer::Tools::CreateProjectTool < TaskServer::Tools::Base
  tool_name "create_project"
  tool_description "Create a project. Names are unique, ignoring case."
  set_additive_hint
  input_schema({
    type: "object",
    required: ["name"],
    properties: {name: {type: "string"}},
    additionalProperties: false
  })

  def call(**arguments)
    name = arguments[:name]

    @projects_store.create(name:)
  end
end
