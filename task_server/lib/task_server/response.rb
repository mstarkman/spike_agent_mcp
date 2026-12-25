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
      build_error_response(status: 400, code: -32700, message: "Parse error")
    when TaskServer::InvalidMethodError
      build_error_response(status: 404, code: -32601, message: "Method not found: #{@request.requested_method}")
    else
      raise e
    end
  end

  def build_error_response(status:, code:, message:)
    [
      status,
      wrapper.merge({
        error: {
          code:,
          message:
        }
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
