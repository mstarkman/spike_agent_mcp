require_relative "lib/agent"
require_relative "lib/approval"
require_relative "lib/skills"
require_relative "lib/task_tools"
require_relative "lib/test_mode"
require_relative "lib/toolbox"

$stdout.sync = true

server = "http://127.0.0.1:9292"
testing = ARGV.delete("--test")
auto = ARGV.delete("--auto")

puts "Test mode: you are running in test mode!!!" if testing
puts "Auto mode: destructive tools will run without asking." if auto

tools = TaskTools.new("#{server}/#{testing ? "mcp-test" : "mcp"}")
toolbox = Toolbox.new(tools, Skills.new(File.join(__dir__, "skills")))

# Both modes build their agents here, so the tests check what you really use.
new_agent = lambda do |**options|
  Agent.new(tools: toolbox, **options)
end

if testing
  models = ARGV.empty? ? [Agent::DEFAULT_MODEL] : ARGV
  TestMode.new(new_agent, tools).run(models)
  exit
end

approval = auto ? AlwaysYes.new : Approval.new

log = File.open("agent.log", "a")
log.sync = true

agent = new_agent.call(approval:, log:)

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
