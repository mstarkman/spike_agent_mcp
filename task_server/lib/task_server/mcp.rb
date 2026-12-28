class TaskServer::Mcp
  attr_reader :headers

  def initialize(test: false, headers: {})
    @test = test
    @db = test ? TaskServer::Database.test_db : TaskServer::Database.db
    @headers = headers
  end

  def handle(body:)
    request = TaskServer::Request.load(body:, headers:)
    request.validate
    result = handle_method(method: request.requested_method, params: request.params)
    TaskServer::Response.success(request:, result:)
  rescue TaskServer::Error => e
    TaskServer::Response.error(request:, e:)
  rescue => e
    warn e.full_message
    TaskServer::Response.error(request:, e: TaskServer::InternalError.new("Internal error"))
  end

  private

  attr_reader :db

  def tasks_store = @tasks_store ||= TaskServer::TasksStore.new(db:)
  def projects_store = @projects_store ||= TaskServer::ProjectsStore.new(db:)

  def handle_method(method:, params:)
    case method
    when "server/discover"
      handle_server_discover
    when "tools/list"
      handle_tools_list
    when "tools/call"
      handle_tools_call(params:)
    end
  end

  def handle_server_discover
    cacheable_result({
      supportedVersions: ["2026-07-28"],
      capabilities: {"tools" => {}}
    })
  end

  def tools
    list = [
      TaskServer::Tools::ListProjectsTool,
      TaskServer::Tools::CreateProjectTool,
      TaskServer::Tools::ListTasksTool,
      TaskServer::Tools::CreateTaskTool,
      TaskServer::Tools::CompleteTaskTool,
      TaskServer::Tools::DeleteTaskTool
    ]
    list << TaskServer::Tools::ClearTestDataTool if @test
    list
  end

  def handle_tools_list
    cacheable_result({
      tools: tools.map(&:metadata)
    })
  end

  def handle_tools_call(params:)
    tool = tools.find { |t| t.tool_name == params[:name] }

    raise TaskServer::InvalidToolName if tool.nil?

    content_text = tool.call(projects_store:, tasks_store:, **params[:arguments])

    complete_result({
      content: [{
        type: "text",
        text: JSON.generate(content_text)
      }],
      isError: false
    })
  rescue TaskServer::ToolError => e
    complete_result({
      content: [{
        type: "text",
        text: e.message
      }],
      isError: true
    })
  end

  def cacheable_result(details = {})
    complete_result(details).merge({
      ttlMs: 0,
      cacheScope: "private"
    })
  end

  def complete_result(details = {})
    {
      resultType: "complete",
      _meta: {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
    }.merge(details)
  end
end
