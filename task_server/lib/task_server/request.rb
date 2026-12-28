class TaskServer::Request
  VALID_METHODS = %w[server/discover tools/list tools/call]

  attr_reader :json

  class << self
    def load(body:, headers:)
      instance = new(headers:)
      instance.load(body:)
      instance
    end
  end

  def initialize(headers:)
    @headers = headers
  end

  def load(body:)
    @json = JSON.parse(body, symbolize_names: true)
  rescue JSON::ParserError
    raise TaskServer::ParseError, "Parse error"
  end

  def requested_method
    @json[:method]
  end

  def request_id
    return unless @json.is_a?(Hash)

    id = @json[:id]

    id if id.is_a?(Integer) || id.is_a?(String)
  end

  def params
    @json[:params] || {}
  end

  def meta
    params[:_meta] || {}
  end

  def validate
    raise TaskServer::MissingOneRequestWithIdError, "Expected one request with an id." unless one_request_with_id?
    raise TaskServer::MissingMethodError if requested_method.nil?
    raise TaskServer::MethodNotStringError unless requested_method.is_a?(String)

    raise TaskServer::InvalidParamsError, "Invalid params: 'params' must be an object" unless object_or_missing?(@json[:params])
    raise TaskServer::InvalidParamsError, "Invalid params: '_meta' must be an object" unless object_or_missing?(params[:_meta])

    raise TaskServer::HeaderMismatchError, "Mcp-Method is nil but the body says \"#{requested_method}\"" if @headers[:method].nil?
    raise TaskServer::HeaderMismatchError, "Mcp-Method is \"#{@headers[:method]}\" but the body says \"#{requested_method}\"" unless @headers[:method] == requested_method

    if decode_header(@headers[:name]).nil? && !params[:name].nil?
      raise TaskServer::HeaderMismatchError, "Mcp-Name is nil but the body says \"#{params[:name]}\""
    end

    if !decode_header(@headers[:name]).nil? && params[:name].nil?
      raise TaskServer::HeaderMismatchError, "Mcp-Name is \"#{decode_header(@headers[:name])}\" but the body says nil"
    end

    if decode_header(@headers[:name]) != params[:name]
      raise TaskServer::HeaderMismatchError, "Mcp-Name is \"#{decode_header(@headers[:name])}\" but the body says \"#{params[:name]}\""
    end

    body_version = meta[:"io.modelcontextprotocol/protocolVersion"]

    if @headers[:protocol_version].nil? && !body_version.nil?
      raise TaskServer::HeaderMismatchError, "MCP-Protocol-Version is nil but the body says \"#{body_version}\""
    end

    if body_version && @headers[:protocol_version] != body_version
      raise TaskServer::HeaderMismatchError, "MCP-Protocol-Version is \"#{@headers[:protocol_version]}\" but the body says \"#{body_version}\""
    end

    missing = missing_meta_fields

    raise TaskServer::InvalidMetaError, "Missing from _meta: #{missing.join(", ")}" if missing.any?
    raise TaskServer::UnsupportedVersionError unless body_version == "2026-07-28"

    raise TaskServer::InvalidMethodError unless VALID_METHODS.include?(requested_method)
    raise TaskServer::InvalidCursorError, "Invalid cursor" if params.has_key?(:cursor)

    unless object_or_missing?(params[:arguments])
      raise TaskServer::InvalidArgumentsError, "Invalid params for tools/call: 'arguments' must be an object"
    end
  end

  private

  def one_request_with_id?
    return false unless @json.is_a?(Hash)
    return false unless @json.has_key?(:id)
    return false unless @json[:id].is_a?(Integer) || @json[:id].is_a?(String)
    return false unless @json.has_key?(:jsonrpc)
    return false unless @json[:jsonrpc] == "2.0"

    true
  end

  def object_or_missing?(value)
    value.nil? || value.is_a?(Hash)
  end

  def missing_meta_fields
    %w[protocolVersion clientCapabilities].reject { |field| meta.has_key?(:"io.modelcontextprotocol/#{field}") }
  end

  def decode_header(value)
    encoded = value&.[](/\A=\?base64\?(.*)\?=\z/, 1)
    return value unless encoded

    encoded.unpack1("m0").force_encoding("UTF-8")
  rescue ArgumentError
    value
  end
end
