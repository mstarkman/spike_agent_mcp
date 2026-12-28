module TaskServer
  class Error < StandardError; end
  class InvalidMethodError < Error; end
  class MissingMethodError < Error; end
  class MethodNotStringError < Error; end
  class InvalidToolName < Error; end
  class HeaderMismatchError < Error; end
  class UnsupportedVersionError < Error; end

  class ParseError < Error
    def status = 400
    def code = -32700
  end

  class MissingOneRequestWithIdError < ParseError
    def status = 400
    def code = -32600
  end

  class InvalidMetaError < ParseError
    def status = 400
    def code = -32602
  end

  class InvalidCursorError < ParseError
    def status = 400
    def code = -32602
  end

  class InvalidArgumentsError < ParseError
    def status = 400
    def code = -32602
  end

  class InvalidParamsError < ParseError
    def status = 400
    def code = -32602
  end

  class InternalError < ParseError
    def status = 500
    def code = -32603
  end

  class ToolError < Error; end
end

Dir[File.join(__dir__, "task_server", "**", "*.rb")].sort.each { |file| require file }
