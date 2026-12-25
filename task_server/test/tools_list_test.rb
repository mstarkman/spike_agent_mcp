require_relative "test_helper"
require "json"

# The exchange in docs/wire-messages.md#toolslist
class ToolsListTest < IntegrationTest
  READS = {"readOnlyHint" => true}
  ADDS = {"readOnlyHint" => false, "destructiveHint" => false}
  CHANGES = {"readOnlyHint" => false, "destructiveHint" => true}

  TOOLS = [
    {
      "name" => "list_projects",
      "description" => "List up to 50 projects with their ids and names.",
      "annotations" => READS,
      "inputSchema" => {"type" => "object", "additionalProperties" => false}
    },
    {
      "name" => "create_project",
      "description" => "Create a project. Names are unique, ignoring case.",
      "annotations" => ADDS,
      "inputSchema" => {
        "type" => "object",
        "required" => ["name"],
        "properties" => {"name" => {"type" => "string"}},
        "additionalProperties" => false
      }
    },
    {
      "name" => "list_tasks",
      "description" => "List up to 50 tasks, soonest due first. Shows open tasks unless you pass status.",
      "annotations" => READS,
      "inputSchema" => {
        "type" => "object",
        "properties" => {
          "status" => {"type" => "string", "enum" => ["open", "done", "all"], "default" => "open"},
          "id" => {"type" => "integer"},
          "project_id" => {"type" => "integer"},
          "parent_id" => {"type" => "integer"}
        },
        "additionalProperties" => false
      }
    },
    {
      "name" => "create_task",
      "description" => "Create a task. Pass parent_id to make it a subtask, which puts it in its parent's project.",
      "annotations" => ADDS,
      "inputSchema" => {
        "type" => "object",
        "required" => ["title"],
        "properties" => {
          "title" => {"type" => "string"},
          "due_on" => {"type" => "string", "description" => "YYYY-MM-DD"},
          "project_id" => {"type" => "integer"},
          "parent_id" => {"type" => "integer"}
        },
        "additionalProperties" => false
      }
    },
    {
      "name" => "complete_task",
      "description" => "Mark a task done by id. Safe to call twice.",
      "annotations" => CHANGES,
      "inputSchema" => {
        "type" => "object",
        "required" => ["id"],
        "properties" => {"id" => {"type" => "integer"}},
        "additionalProperties" => false
      }
    },
    {
      "name" => "delete_task",
      "description" => "Permanently delete one task by id. Can't be undone. A task with subtasks can't be deleted until they are.",
      "annotations" => CHANGES,
      "inputSchema" => {
        "type" => "object",
        "required" => ["id"],
        "properties" => {"id" => {"type" => "integer"}},
        "additionalProperties" => false
      }
    }
  ]

  # Only /mcp-test has this one.
  CLEAR_TEST_DATA = {
    "name" => "clear_test_data",
    "description" => "Delete every project and task in the test database.",
    "annotations" => CHANGES,
    "inputSchema" => {"type" => "object", "additionalProperties" => false}
  }

  def test_tools_list_returns_every_tool_for_mcp
    response = send_request("POST", "/mcp", body: JSON.generate(
      jsonrpc: "2.0",
      id: 1,
      method: "tools/list",
      params: {
        _meta: {
          "io.modelcontextprotocol/protocolVersion" => "2026-07-28",
          "io.modelcontextprotocol/clientInfo" => {name: "example-client", version: "1.0.0"},
          "io.modelcontextprotocol/clientCapabilities" => {}
        }
      }
    ), headers: {
      "Content-Type" => "application/json",
      "Accept" => "application/json, text/event-stream",
      "MCP-Protocol-Version" => "2026-07-28",
      "Mcp-Method" => "tools/list"
    })

    assert_equal "200", response.code
    assert_equal "application/json", response["content-type"]
    assert_equal(
      {
        "jsonrpc" => "2.0",
        "id" => 1,
        "result" => {
          "resultType" => "complete",
          "tools" => TOOLS,
          "ttlMs" => 0,
          "cacheScope" => "private",
          "_meta" => {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
        }
      },
      JSON.parse(response.body)
    )
  end

  def test_tools_list_returns_every_tool_for_mcp_test
    response = send_request("POST", "/mcp-test", body: JSON.generate(
      jsonrpc: "2.0",
      id: 1,
      method: "tools/list",
      params: {
        _meta: {
          "io.modelcontextprotocol/protocolVersion" => "2026-07-28",
          "io.modelcontextprotocol/clientInfo" => {name: "example-client", version: "1.0.0"},
          "io.modelcontextprotocol/clientCapabilities" => {}
        }
      }
    ), headers: {
      "Content-Type" => "application/json",
      "Accept" => "application/json, text/event-stream",
      "MCP-Protocol-Version" => "2026-07-28",
      "Mcp-Method" => "tools/list"
    })

    assert_equal "200", response.code
    assert_equal "application/json", response["content-type"]
    assert_equal(
      {
        "jsonrpc" => "2.0",
        "id" => 1,
        "result" => {
          "resultType" => "complete",
          "tools" => [*TOOLS, CLEAR_TEST_DATA],
          "ttlMs" => 0,
          "cacheScope" => "private",
          "_meta" => {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
        }
      },
      JSON.parse(response.body)
    )
  end
end
