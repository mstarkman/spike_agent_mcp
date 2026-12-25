require "roda"
require_relative "lib/task_server"

class App < Roda
  plugin :common_logger
  plugin :halt

  LOCAL_HOSTS = %w[127.0.0.1 localhost].freeze

  route do |r|
    r.halt [403, {}, []] if env["HTTP_ORIGIN"] || !LOCAL_HOSTS.include?(r.host)

    r.halt [405, {"allow" => "POST"}, []] unless r.post?

    r.post("mcp") do
      mcp.handle
    end

    r.post("mcp-test") do
      test_mcp.handle
    end
  end

  private

  def mcp = @mcp ||= ::TaskServer::Mcp.new
  def test_mcp = @test_mcp ||= ::TaskServer::Mcp.new(test: true)
end
