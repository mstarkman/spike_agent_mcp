require "roda"

class App < Roda
  plugin :common_logger
  plugin :halt

  route do |r|
    r.get("mcp") do
      "mcp"
    end

    r.get("mcp-gem") do
      "mcp-gem"
    end

    r.get("mcp-test") do
      "mcp-test"
    end
  end
end
