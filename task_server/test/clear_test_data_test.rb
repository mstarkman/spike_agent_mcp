require_relative "test_helper"

# The exchange in docs/wire-messages.md#clear_test_data. json_rpc_errors_test.rb
# checks that /mcp doesn't have this tool.
class ClearTestDataTest < IntegrationTest
  def setup
    clear_test_database
  end

  def test_clear_test_data_deletes_every_project_and_task
    project_id = projects.insert(name: "Newsletter launch")
    parent_id = tasks.insert(title: "Choose an email platform", project_id:)
    tasks.insert(title: "Compare three platforms", project_id:, parent_id:)
    tasks.insert(title: "Learn MCP", completed_at: Time.now)

    assert_cleared call_tool("clear_test_data", id: 9, arguments: {})
  end

  def test_new_ids_start_at_1_again
    projects.insert(name: "Newsletter launch")
    tasks.insert(title: "Learn MCP")

    assert_cleared call_tool("clear_test_data", id: 9, arguments: {})

    assert_equal 1, projects.insert(name: "Website redesign")
    assert_equal 1, tasks.insert(title: "Write the agent")
  end

  def test_clearing_an_empty_database_works
    assert_cleared call_tool("clear_test_data", id: 9, arguments: {})
  end

  def test_missing_arguments_are_treated_as_empty
    tasks.insert(title: "Learn MCP")

    assert_cleared call_tool("clear_test_data", id: 9)
  end

  def test_any_argument_is_refused_and_nothing_is_deleted
    tasks.insert(title: "Learn MCP")

    response = call_tool("clear_test_data", id: 9, arguments: {id: 1})

    assert_tool_error "Unknown argument: id. clear_test_data takes no arguments.", response, id: 9
    assert_equal ["Learn MCP"], tasks.select_map(:title)
  end

  private

  # The text is JSON, so the quotes are part of it.
  def assert_cleared(response)
    assert_equal '"Cleared."', assert_tool_success(response, id: 9)
    assert_empty tasks.all
    assert_empty projects.all
  end
end
