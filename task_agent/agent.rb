require_relative "lib/agent"
require_relative "lib/approval"
require_relative "lib/task_tools"
require_relative "lib/toolbox"
require_relative "lib/skills"

$stdout.sync = true

server = "http://127.0.0.1:9292"
test = ARGV.delete("--test")
auto = ARGV.delete("--auto")

puts "Test mode: you are running in test mode!!!" if test
puts "Auto mode: destructive tools will run without asking." if auto

tools = TaskTools.new("#{server}/#{test ? "mcp-test" : "mcp"}")
toolbox = Toolbox.new(tools, Skills.new(File.join(__dir__, "skills")))
approval = auto ? AlwaysYes.new : Approval.new

agent = Agent.new(tools: toolbox, approval:)

loop do
  print "\nWhat do you want to do? "
  request = $stdin.gets&.strip
  break if request.nil? || request == "exit"
  next if request.empty?

  puts agent.handle(request)
rescue => e
  puts e.full_message
  puts "That didn't finish: #{e.message}. Check your task list before you try again."
end

puts "Good-bye! :wave:"
