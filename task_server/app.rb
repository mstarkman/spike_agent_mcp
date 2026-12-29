require "roda"
require_relative "lib/task_server"

class App < Roda
  plugin :common_logger unless ENV["RACK_ENV"] == "test"
  plugin :halt
  plugin :json

  LOCAL_HOSTS = %w[127.0.0.1 localhost].freeze

  route do |r|
    r.halt [403, {}, []] if env["HTTP_ORIGIN"] || !LOCAL_HOSTS.include?(r.host)

    r.halt [405, {"allow" => "POST"}, []] unless r.post?

    r.is(%w[mcp mcp-test]) do |path|
      headers = {
        protocol_version: env["HTTP_MCP_PROTOCOL_VERSION"],
        method: env["HTTP_MCP_METHOD"],
        name: env["HTTP_MCP_NAME"]
      }

      mcp_responder = (path == "mcp") ? TaskServer::Mcp.new(headers:) : TaskServer::Mcp.new(test: true, headers:)
      request_body = r.body.read
      warn "body: #{request_body.gsub(/\s*\n\s*/, " ")}" unless ENV["RACK_ENV"] == "test"

      status, body = mcp_responder.handle(body: request_body)
      response.status = status
      body
    end
  end
end
