require "roda"

class App < Roda
  plugin :common_logger
  plugin :halt

  route do |r|
    r.post("mcp") do
      "mcp"
    end

    r.post("mcp-gem") do
      "mcp-gem"
    end

    r.post("mcp-test") do
      "mcp-test"
    end
  end
end
