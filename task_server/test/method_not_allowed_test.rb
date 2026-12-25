require_relative "test_helper"

class MethodNotAllowedTest < IntegrationTest
  %w[/mcp /mcp-test].each do |path|
    %w[GET PUT PATCH DELETE].each do |verb|
      define_method("test_#{verb}_#{path}_returns_405") do
        response = send_request(verb, path)

        assert_equal "405", response.code
        assert_equal "POST", response["allow"]
        assert_empty response.body
      end
    end
  end

  # Without this, an app that answered 405 to everything would pass.
  # Only /mcp-test, because /mcp uses the real database.
  def test_POST_is_allowed
    response = send_request("POST", "/mcp-test")

    refute_equal "405", response.code
  end
end
