class TaskServer::Request
  VALID_METHODS = %w[server/discover tools/list tools/call]

  attr_reader :json

  class << self
    def load(body:)
      instance = new
      instance.load(body:)
      instance
    end
  end

  def load(body:)
    @json = JSON.parse(body, symbolize_names: true)
  rescue JSON::ParserError
    raise TaskServer::ParseError
  end

  def requested_method
    @json[:method]
  end

  def request_id
    @json[:id]
  end

  def params
    @json[:params]
  end

  def validate
    raise TaskServer::InvalidMethodError unless VALID_METHODS.include?(requested_method)
  end
end
