require_relative "../lib/task_tools"

# agent.rb always connects to /mcp, your real tasks. The tests load this file
# before it, so the agent connects to TASKS_URL instead. Without TASKS_URL it
# fails, rather than touching the real tasks.
TaskTools.prepend(Module.new do
  def initialize(_url) = super(ENV.fetch("TASKS_URL"))
end)
