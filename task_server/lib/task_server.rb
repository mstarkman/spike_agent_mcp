module TaskServer
  class Error < StandardError; end
  class InvalidMethodError < Error; end
  class ParseError < Error; end
  class ToolError < Error; end
end

Dir[File.join(__dir__, "task_server", "**", "*.rb")].sort.each { |file| require file }
