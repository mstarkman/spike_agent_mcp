require_relative "test_helper"
require "json"

# docs/wire-messages.md#json-rpc-errors, except -32601, which is in
# not_found_test.rb
class JsonRpcErrorsTest < IntegrationTest
  VERSION = "2026-07-28"
  META = {
    "io.modelcontextprotocol/protocolVersion" => VERSION,
    "io.modelcontextprotocol/clientInfo" => {name: "example-client", version: "1.0.0"},
    "io.modelcontextprotocol/clientCapabilities" => {}
  }

  def setup
    clear_test_database
  end

  # -32700: parse error

  def test_a_body_that_is_not_json_is_a_parse_error
    response = post('{"jsonrpc": "2.0", "id": 20, "method": oops', method: "tools/list")

    assert_error response, status: 400, code: -32700, message: "Parse error"
  end

  def test_an_empty_body_is_a_parse_error
    assert_error post("", method: "tools/list"), status: 400, code: -32700, message: "Parse error"
  end

  # -32600: invalid request

  def test_a_list_of_requests_is_invalid
    assert_invalid_request [{jsonrpc: "2.0", id: 21, method: "tools/list"}]
  end

  {"a_string" => "hello", "a_number" => 42, "null" => nil}.each do |name, body|
    define_method("test_a_body_that_is_#{name}_is_invalid") do
      assert_invalid_request body
    end
  end

  {"null" => nil, "a_decimal" => 1.5, "a_boolean" => true, "a_list" => [1], "an_object" => {a: 1}}.each do |name, id|
    define_method("test_an_id_that_is_#{name}_is_invalid_and_left_out") do
      assert_invalid_request({jsonrpc: "2.0", id:, method: "tools/list", params: {_meta: META}})
    end
  end

  def test_a_missing_jsonrpc_is_invalid
    assert_invalid_request({id: 21, method: "tools/list", params: {_meta: META}}, id: 21)
  end

  def test_a_jsonrpc_that_is_not_2_0_is_invalid
    assert_invalid_request({jsonrpc: "1.0", id: 21, method: "tools/list", params: {_meta: META}}, id: 21)
  end

  def test_a_missing_method_is_invalid
    assert_invalid_request({jsonrpc: "2.0", id: 21, params: {_meta: META}}, id: 21)
  end

  def test_a_method_that_is_not_a_string_is_invalid
    assert_invalid_request({jsonrpc: "2.0", id: 21, method: 5, params: {_meta: META}}, id: 21)
  end

  def test_an_invalid_request_gets_its_string_id_back
    assert_invalid_request({id: "list-1", method: "tools/list", params: {_meta: META}}, id: "list-1")
  end

  # -32020: header mismatch

  def test_an_mcp_method_that_does_not_match_is_refused
    response = rpc("tools/list", id: 22, headers: {"Mcp-Method" => "tools/call"})

    assert_header_mismatch response, 'Mcp-Method is "tools/call" but the body says "tools/list"', id: 22
  end

  def test_a_missing_mcp_method_is_refused
    response = rpc("tools/list", id: 22, headers: {"Mcp-Method" => nil})

    assert_header_mismatch response, 'Mcp-Method is nil but the body says "tools/list"', id: 22
  end

  def test_an_mcp_name_that_does_not_match_is_refused
    task_id = tasks.insert(title: "Learn MCP")

    response = rpc("tools/call", id: 23, params: {name: "delete_task", arguments: {id: task_id}},
      headers: {"Mcp-Name" => "list_tasks"})

    assert_header_mismatch response, 'Mcp-Name is "list_tasks" but the body says "delete_task"', id: 23
    assert_equal ["Learn MCP"], tasks.select_map(:title)
  end

  def test_a_missing_mcp_name_is_refused
    response = rpc("tools/call", id: 23, params: {name: "list_tasks", arguments: {}})

    assert_header_mismatch response, 'Mcp-Name is nil but the body says "list_tasks"', id: 23
  end

  def test_a_missing_params_name_is_refused
    response = rpc("tools/call", id: 23, params: {arguments: {}}, headers: {"Mcp-Name" => "list_tasks"})

    assert_header_mismatch response, 'Mcp-Name is "list_tasks" but the body says nil', id: 23
  end

  # The name arrives encoded here, so comparing without decoding would refuse it.
  def test_an_encoded_mcp_name_that_matches_is_accepted
    response = rpc("tools/call", id: 23, params: {name: "list_projects", arguments: {}},
      headers: {"Mcp-Name" => "=?base64?bGlzdF9wcm9qZWN0cw==?="})

    assert_equal "[]", assert_tool_success(response, id: 23)
  end

  def test_a_missing_protocol_version_header_is_refused
    response = rpc("tools/list", id: 24, headers: {"MCP-Protocol-Version" => nil})

    assert_header_mismatch response, 'MCP-Protocol-Version is nil but the body says "2026-07-28"', id: 24
  end

  def test_a_protocol_version_header_that_does_not_match_is_refused
    response = rpc("tools/list", id: 24, headers: {"MCP-Protocol-Version" => "2025-11-25"})

    assert_header_mismatch response, 'MCP-Protocol-Version is "2025-11-25" but the body says "2026-07-28"', id: 24
  end

  def test_an_older_clients_initialize_is_told_which_version_to_speak
    body = {
      jsonrpc: "2.0",
      id: 0,
      method: "initialize",
      params: {
        protocolVersion: "2025-11-25",
        capabilities: {},
        clientInfo: {name: "older-client", version: "1.0.0"}
      }
    }

    response = post(JSON.generate(body), headers: {"MCP-Protocol-Version" => nil})

    assert_header_mismatch response, 'Mcp-Method is nil but the body says "initialize"', id: 0
  end

  # -32602: missing _meta field

  def test_missing_client_capabilities_are_refused
    response = rpc("tools/list", id: 25, meta: META.except("io.modelcontextprotocol/clientCapabilities"))

    assert_error response, id: 25, status: 400, code: -32602, message: "Missing from _meta: clientCapabilities"
  end

  def test_a_missing_protocol_version_in_the_body_is_refused
    response = rpc("tools/list", id: 25, meta: META.except("io.modelcontextprotocol/protocolVersion"))

    assert_error response, id: 25, status: 400, code: -32602, message: "Missing from _meta: protocolVersion"
  end

  {
    "both_fields" => {params: {_meta: {}}},
    "meta" => {params: {}},
    "params" => {}
  }.each do |name, rest|
    define_method("test_missing_#{name}_is_refused") do
      response = post(JSON.generate({jsonrpc: "2.0", id: 25, method: "tools/list", **rest}), method: "tools/list")

      assert_error response, id: 25, status: 400, code: -32602,
        message: "Missing from _meta: protocolVersion, clientCapabilities"
    end
  end

  # -32022: unsupported version

  def test_a_version_the_server_does_not_speak_is_refused
    assert_unsupported_version rpc("tools/list", id: 26, **version_1900), id: 26
  end

  # -32602: invalid params

  def test_any_cursor_is_refused
    response = rpc("tools/list", id: 28, params: {cursor: "abc"})

    assert_error response, id: 28, status: 400, code: -32602, message: "Invalid cursor"
  end

  def test_arguments_that_are_not_an_object_are_refused
    response = call_tool("complete_task", id: 29, arguments: [1])

    assert_error response, id: 29, status: 400, code: -32602,
      message: "Invalid params for tools/call: 'arguments' must be an object"
  end

  {"a_list" => [1], "a_string" => "hello", "a_number" => 5, "false" => false}.each do |name, value|
    define_method("test_params_that_are_#{name}_are_refused") do
      response = post(JSON.generate(jsonrpc: "2.0", id: 29, method: "tools/list", params: value), method: "tools/list")

      assert_error response, id: 29, status: 400, code: -32602, message: "Invalid params: 'params' must be an object"
    end

    define_method("test_a_meta_that_is_#{name}_is_refused") do
      response = rpc("tools/list", id: 29, meta: value)

      assert_error response, id: 29, status: 400, code: -32602, message: "Invalid params: '_meta' must be an object"
    end
  end

  # -32602: unknown tool

  def test_an_unknown_tool_is_refused
    response = call_tool("nope", id: 30, arguments: {})

    assert_error response, id: 30, status: 200, code: -32602, message: "Unknown tool: nope"
  end

  # /mcp uses the real database. The made-up argument is there for safety: if
  # /mcp ever did have this tool, it would refuse the argument and delete nothing.
  def test_mcp_does_not_have_clear_test_data
    response = rpc("tools/call", id: 30, path: "/mcp", headers: {"Mcp-Name" => "clear_test_data"},
      params: {name: "clear_test_data", arguments: {do_not_run: true}})

    assert_error response, id: 30, status: 200, code: -32602, message: "Unknown tool: clear_test_data"
  end

  # -32603: internal error

  # The table goes missing, so the store raises an error nothing expects. The
  # reply must not say what it was.
  def test_an_unexpected_error_is_an_internal_error
    database.rename_table(:projects, :missing_projects)

    response = nil
    _, log = capture_io { response = call_tool("list_projects", id: 31, arguments: {}) }

    assert_error response, id: 31, status: 500, code: -32603, message: "Internal error"
    assert_includes log, "no such table: projects"
  ensure
    database.rename_table(:missing_projects, :projects)
  end

  # Order: each request has two problems, and the earlier check should win

  def test_an_invalid_request_is_checked_before_headers
    response = rpc("tools/list", id: 50, jsonrpc: "1.0", headers: {"Mcp-Method" => nil})

    assert_error response, id: 50, status: 400, code: -32600, message: "Expected one request with an id."
  end

  # The headers can't be compared with params that aren't an object.
  def test_the_shape_of_params_is_checked_before_headers
    response = post(JSON.generate(jsonrpc: "2.0", id: 50, method: "tools/list", params: [1]))

    assert_error response, id: 50, status: 400, code: -32602, message: "Invalid params: 'params' must be an object"
  end

  def test_headers_are_checked_before_meta
    response = rpc("tools/list", id: 50, meta: {}, headers: {"Mcp-Method" => nil})

    assert_header_mismatch response, 'Mcp-Method is nil but the body says "tools/list"', id: 50
  end

  def test_missing_meta_fields_are_checked_before_the_version
    response = rpc("tools/list", id: 50, headers: {"MCP-Protocol-Version" => "1900-01-01"},
      meta: {"io.modelcontextprotocol/protocolVersion" => "1900-01-01"})

    assert_error response, id: 50, status: 400, code: -32602, message: "Missing from _meta: clientCapabilities"
  end

  def test_the_version_is_checked_before_the_method
    assert_unsupported_version rpc("resources/list", id: 50, **version_1900), id: 50
  end

  def test_arguments_are_checked_before_the_tool_name
    response = call_tool("nope", id: 50, arguments: [1])

    assert_error response, id: 50, status: 400, code: -32602,
      message: "Invalid params for tools/call: 'arguments' must be an object"
  end

  private

  # Sends a body exactly as given. A nil header is left out.
  def post(body, method: nil, headers: {}, path: "/mcp-test")
    send_request("POST", path, body:, headers: {
      "Content-Type" => "application/json",
      "Accept" => "application/json, text/event-stream",
      "MCP-Protocol-Version" => VERSION,
      "Mcp-Method" => method,
      **headers
    }.compact)
  end

  # Sends a valid request, apart from whatever the test changes.
  def rpc(method, id:, params: {}, meta: META, headers: {}, path: "/mcp-test", jsonrpc: "2.0")
    post(JSON.generate(jsonrpc:, id:, method:, params: {**params, _meta: meta}), method:, headers:, path:)
  end

  def version_1900
    {
      headers: {"MCP-Protocol-Version" => "1900-01-01"},
      meta: META.merge("io.modelcontextprotocol/protocolVersion" => "1900-01-01")
    }
  end

  # Leave out id when the reply shouldn't have one.
  def assert_error(response, status:, code:, message:, **rest)
    assert_equal status.to_s, response.code
    assert_equal "application/json", response["content-type"]

    data = rest.slice(:data).transform_keys(&:to_s)
    id = rest.slice(:id).transform_keys(&:to_s)
    assert_equal(
      {"jsonrpc" => "2.0", **id, "error" => {"code" => code, "message" => message, **data}},
      JSON.parse(response.body)
    )
  end

  def assert_invalid_request(body, method: "tools/list", **id)
    response = post(JSON.generate(body), method:)

    assert_error response, status: 400, code: -32600, message: "Expected one request with an id.", **id
  end

  def assert_header_mismatch(response, problem, id:)
    assert_error response, id:, status: 400, code: -32020,
      message: "Header mismatch: #{problem}. This server speaks MCP 2026-07-28 only."
  end

  def assert_unsupported_version(response, id:)
    assert_error response, id:, status: 400, code: -32022, message: "Unsupported protocol version",
      data: {"supported" => ["2026-07-28"], "requested" => "1900-01-01"}
  end
end
