require_relative "test_helper"
require "json"

# The exchanges in docs/wire-messages.md#create_project and #tool-errors
class CreateProjectTest < IntegrationTest
  # The test database is shared by the whole run, and project names are unique.
  def setup
    projects.delete
  end

  def test_create_project_saves_the_project_and_returns_it
    response = create_project("Newsletter launch")

    assert_equal "200", response.code
    assert_equal "application/json", response["content-type"]

    body = JSON.parse(response.body)
    # The id and time change on every run, so text is checked separately below.
    text = body.dig("result", "content", 0)&.delete("text")
    assert_equal(
      {
        "jsonrpc" => "2.0",
        "id" => 2,
        "result" => {
          "resultType" => "complete",
          "content" => [{"type" => "text"}],
          "isError" => false,
          "_meta" => {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
        }
      },
      body
    )

    assert_equal ["Newsletter launch"], projects.select_map(:name)

    project = JSON.parse(text)
    assert_equal %w[id name created_at], project.keys
    assert_equal projects.get(:id), project["id"]
    assert_equal "Newsletter launch", project["name"]
    assert_match(/\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4}\z/, project["created_at"])
  end

  def test_a_blank_name_is_refused
    response = create_project("  ")

    assert_tool_error "Name can't be blank.", response
    assert_empty projects.select_map(:name)
  end

  def test_a_name_that_differs_only_by_case_is_refused
    projects.insert(name: "Newsletter launch")

    response = create_project("newsletter LAUNCH")

    assert_tool_error(
      'A project named "newsletter LAUNCH" already exists. Call list_projects to find its id.',
      response
    )
    assert_equal ["Newsletter launch"], projects.select_map(:name)
  end

  private

  def create_project(name)
    send_request("POST", "/mcp-test", body: JSON.generate(
      jsonrpc: "2.0",
      id: 2,
      method: "tools/call",
      params: {
        name: "create_project",
        arguments: {name:},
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
      "Mcp-Method" => "tools/call",
      "Mcp-Name" => "create_project"
    })
  end

  def assert_tool_error(text, response)
    assert_equal "200", response.code
    assert_equal "application/json", response["content-type"]
    assert_equal(
      {
        "jsonrpc" => "2.0",
        "id" => 2,
        "result" => {
          "resultType" => "complete",
          "content" => [{"type" => "text", "text" => text}],
          "isError" => true,
          "_meta" => {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
        }
      },
      JSON.parse(response.body)
    )
  end

  def projects
    IntegrationTest.port # loads the app, which defines TaskServer
    TaskServer::Database.test_db[:projects]
  end
end
