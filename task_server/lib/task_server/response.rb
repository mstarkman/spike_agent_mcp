class TaskServer::Response
  class << self
    def error(request:, e:)
      new(request:).send(:error, e:)
    end

    def success(request:, result:)
      new(request:).send(:success, result:)
    end
  end

  def initialize(request:)
    @request = request
  end

  private

  def success(result:)
    build_success_response(result:)
  end

  def build_success_response(result:)
    [
      200,
      wrapper.merge(result:)
    ]
  end

  def error(e:)
    case e
    when TaskServer::ParseError
      build_error_response(status: e.status, code: e.code, message: e.message)
    when TaskServer::InvalidMethodError
      build_error_response(status: 404, code: -32601, message: "Method not found: #{@request.requested_method}")
    when TaskServer::MissingMethodError
      build_error_response(status: 400, code: -32600, message: "Expected one request with an id.")
    when TaskServer::MethodNotStringError
      build_error_response(status: 400, code: -32600, message: "Expected one request with an id.")
    when TaskServer::HeaderMismatchError
      build_error_response(status: 400, code: -32020, message: "Header mismatch: #{e.message}. This server speaks MCP 2026-07-28 only.")
    when TaskServer::UnsupportedVersionError
      build_error_response(status: 400, code: -32022, message: "Unsupported protocol version", data: {
        supported: ["2026-07-28"],
        requested: @request.meta[:"io.modelcontextprotocol/protocolVersion"]
      })
    when TaskServer::InvalidToolName
      build_error_response(status: 200, code: -32602, message: "Unknown tool: #{@request.params[:name]}")
    else
      raise e
    end
  end

  def build_error_response(status:, code:, message:, data: nil)
    [
      status,
      wrapper.merge({
        error: {code:, message:, data:}.compact
      })
    ]
  end

  def wrapper
    {
      jsonrpc: "2.0",
      id: @request&.request_id
    }.compact
  end
end
