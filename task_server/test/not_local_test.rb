require_relative "test_helper"

# docs/wire-messages.md#403-not-local
class NotLocalTest < IntegrationTest
  %w[/mcp /mcp-test].each do |path|
    define_method("test_#{path}_refuses_any_origin") do
      assert_forbidden send_request("POST", path, headers: {"Origin" => "https://evil.example"})
    end

    define_method("test_#{path}_refuses_a_local_origin_too") do
      assert_forbidden send_request("POST", path, headers: {"Origin" => "http://127.0.0.1:9292"})
    end

    define_method("test_#{path}_refuses_a_host_that_is_not_local") do
      assert_forbidden send_request("POST", path, headers: {"Host" => "evil.example"})
    end
  end

  # 403 is checked before 405 and 404
  def test_a_get_that_is_not_local_returns_403
    assert_forbidden send_request("GET", "/mcp", headers: {"Origin" => "https://evil.example"})
  end

  def test_an_unknown_path_that_is_not_local_returns_403
    assert_forbidden send_request("POST", "/nope", headers: {"Origin" => "https://evil.example"})
  end

  # Without this, an app that answered 403 to everything would pass.
  %w[127.0.0.1:9292 localhost:9292].each do |host|
    define_method("test_#{host}_is_local") do
      refute_equal "403", send_request("POST", "/mcp-test", headers: {"Host" => host}).code
    end
  end

  private

  def assert_forbidden(response)
    assert_equal "403", response.code
    assert_empty response.body.to_s
  end
end
