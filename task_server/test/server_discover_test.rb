require_relative "test_helper"
require "json"

# The exchange in docs/wire-messages.md#serverdiscover
class ServerDiscoverTest < IntegrationTest
  def test_server_discover_returns_the_version_and_capabilities
    response = send_request("POST", "/mcp-test", body: JSON.generate(
      jsonrpc: "2.0",
      id: "discover-1",
      method: "server/discover",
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
      "Mcp-Method" => "server/discover"
    })

    assert_equal "200", response.code
    assert_equal "application/json", response["content-type"]
    assert_equal(
      {
        "jsonrpc" => "2.0",
        "id" => "discover-1",
        "result" => {
          "resultType" => "complete",
          "supportedVersions" => ["2026-07-28"],
          "capabilities" => {"tools" => {}},
          "ttlMs" => 0,
          "cacheScope" => "private",
          "_meta" => {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
        }
      },
      JSON.parse(response.body)
    )
  end
end
