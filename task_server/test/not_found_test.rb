require_relative "test_helper"
require "json"

class NotFoundTest < IntegrationTest
  %w[/ /nope /mcp/extra /mcp-test/extra].each do |path|
    define_method("test_POST_#{path}_returns_404") do
      response = send_request("POST", path)

      assert_equal "404", response.code
      assert_empty response.body
    end
  end

  # Without this, an app that answered 404 to everything would pass.
  # Only /mcp-test, because /mcp uses the real database.
  def test_a_real_path_is_found
    response = send_request("POST", "/mcp-test")

    refute_equal "404", response.code
  end

  # The path exists but the JSON-RPC method doesn't, so this 404 has a body.
  def test_unknown_method_returns_404_with_a_json_rpc_error
    response = send_request("POST", "/mcp-test", body: JSON.generate(
      jsonrpc: "2.0",
      id: 27,
      method: "resources/list",
      params: {
        _meta: {
          "io.modelcontextprotocol/protocolVersion" => "2026-07-28",
          "io.modelcontextprotocol/clientCapabilities" => {}
        }
      }
    ), headers: {
      "Content-Type" => "application/json",
      "Accept" => "application/json, text/event-stream",
      "MCP-Protocol-Version" => "2026-07-28",
      "Mcp-Method" => "resources/list"
    })

    assert_equal "404", response.code
    assert_equal "application/json", response["content-type"]
    assert_equal(
      {"jsonrpc" => "2.0", "id" => 27, "error" => {"code" => -32601, "message" => "Method not found: resources/list"}},
      JSON.parse(response.body)
    )
  end
end
