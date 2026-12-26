ENV["RACK_ENV"] = "test" # turns off request logging in app.rb

require "json"
require "minitest/autorun"
require "net/http"
require "puma"
require "puma/server"
require "rack/builder"

# Every test is an integration test: it sends real HTTP to the real app,
# loaded from config.ru and running on Puma.
class IntegrationTest < Minitest::Test
  HOST = "127.0.0.1"

  # Starts one server for the whole run, on any free port.
  def self.port
    @@port ||= begin
      app = Rack::Builder.parse_file(File.expand_path("../config.ru", __dir__))
      # Puma prints only the error message, so print the backtrace too.
      show_error = ->(e) {
        warn e.full_message
        [500, {}, []]
      }
      server = Puma::Server.new(app, nil, log_writer: Puma::LogWriter.stdio, lowlevel_error_handler: show_error)
      port = server.add_tcp_listener(HOST, 0).addr[1]
      server.run
      Minitest.after_run { server.stop(true) }
      port
    end
  end

  def send_request(verb, path, body: nil, headers: {})
    Net::HTTP.start(HOST, IntegrationTest.port) do |http|
      http.send_request(verb, path, body, headers)
    end
  end

  # Sends a tools/call request to /mcp-test. Leave out arguments to send none.
  def call_tool(name, id:, **params)
    send_request("POST", "/mcp-test", body: JSON.generate(
      jsonrpc: "2.0",
      id:,
      method: "tools/call",
      params: {
        name:,
        **params,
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
      "Mcp-Name" => name
    })
  end

  # Checks everything except text, which it returns.
  def assert_tool_success(response, id:)
    body = assert_tool_result(response)
    text = body.dig("result", "content", 0)&.delete("text")
    assert_equal tool_result(id:, content: {"type" => "text"}, is_error: false), body
    text
  end

  def assert_tool_error(text, response, id:)
    body = assert_tool_result(response)
    # Checked first, so a wrong message fails with just the message.
    assert_equal text, body.dig("result", "content", 0, "text")
    assert_equal tool_result(id:, content: {"type" => "text", "text" => text}, is_error: true), body
  end

  # The test database is shared by the whole run. Tasks go first because they
  # point at projects.
  def clear_test_database
    tasks.delete
    projects.delete
  end

  def projects = database[:projects]

  def tasks = database[:tasks]

  private

  def database
    IntegrationTest.port # loads the app, which defines TaskServer
    TaskServer::Database.test_db
  end

  def assert_tool_result(response)
    assert_equal "200", response.code
    assert_equal "application/json", response["content-type"]
    JSON.parse(response.body)
  end

  def tool_result(id:, content:, is_error:)
    {
      "jsonrpc" => "2.0",
      "id" => id,
      "result" => {
        "resultType" => "complete",
        "content" => [content],
        "isError" => is_error,
        "_meta" => {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
      }
    }
  end
end
