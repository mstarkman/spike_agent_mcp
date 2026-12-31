require "json"
require "socket"

# Stands in for the Claude API. It sends your replies in order, then repeats the last one.
class ScriptedClaude
  attr_reader :requests # the body of every request it got

  def self.text(text, stop_reason: "end_turn")
    {stop_reason: stop_reason, content: [{type: "text", text: text}]}
  end

  # Each call is [tool name, input].
  def self.tools(*calls)
    content = calls.each_with_index.map do |(name, input), index|
      {type: "tool_use", id: "toolu_#{index}", name: name, input: input}
    end
    {stop_reason: "tool_use", content: content}
  end

  def initialize(replies)
    @replies = replies.dup
    @requests = []
    @server = TCPServer.new("127.0.0.1", 0) # 0 means any free port
    @thread = Thread.new { loop { respond(@server.accept) } }
  end

  def url = "http://127.0.0.1:#{@server.addr[1]}"

  def stop
    @thread.kill
    @server.close
  end

  private

  def respond(socket)
    length = 0
    while (line = socket.gets.to_s.chomp) != ""
      length = line.split(":")[1].to_i if line.downcase.start_with?("content-length:")
    end
    @requests << JSON.parse(socket.read(length), symbolize_names: true)

    reply = (@replies.size > 1) ? @replies.shift : @replies.first
    body = JSON.generate(id: "msg_1", type: "message", role: "assistant", model: "scripted", stop_sequence: nil,
      usage: {input_tokens: 1, output_tokens: 1}, **reply)
    socket.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\n" \
                 "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
  ensure
    socket.close
  end
end
