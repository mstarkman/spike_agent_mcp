class TaskServer::Tools::ClearTestDataTool < TaskServer::Tools::Base
  tool_name "clear_test_data"
  tool_description "Delete every project and task in the test database."
  set_read_only_hint
  set_destructive_hint
  input_schema({
    type: "object",
    additionalProperties: false
  })
end
