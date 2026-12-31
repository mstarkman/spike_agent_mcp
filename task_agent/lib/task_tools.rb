require "mcp"

class TaskTools
  CLEAR = "clear_test_data"

  def initialize(url)
    @client = MCP::Client.new(transport: MCP::Client::HTTP.new(url:))
    @client.connect
  end

  def definitions
    tools.reject { |tool| tool.name == CLEAR }.map do |tool|
      {
        name: tool.name,
        description: tool.description,
        input_schema: tool.input_schema
      }
    end
  end

  def destructive?(name)
    hints = tools.find { |tool| tool.name == name }&.annotations || {}

    !hints["readOnlyHint"] && hints["destructiveHint"] != false
  end

  # The title of the task a call is about, or nil if it isn't about one task.
  def describe(input)
    return unless input[:id]

    task = call!("list_tasks", id: input[:id], status: "all").first
    task ? task[:title].inspect : "title not found"
  end

  def call(name, input)
    return ["There is no tool called #{name}", true] if name == CLEAR

    send_call(name, input)
  end

  # Runs a tool for our own code. Returns the data, or raises if it failed.
  def call!(name, **input)
    text, failed = send_call(name, input)
    raise "#{name} failed: #{text}" if failed

    JSON.parse(text, symbolize_names: true)
  end

  private

  def tools = @list ||= @client.tools

  def send_call(name, input)
    result = @client.call_tool(name:, arguments: input)["result"]
    content = result["content"].map { |part| part["text"] }.join("\n")
    is_error = result["isError"]

    [content, is_error]
  rescue MCP::Client::ServerError => e
    [e.message, true]
  end
end
