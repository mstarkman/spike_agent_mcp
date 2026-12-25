class TaskServer::Mcp
  def initialize(test: false)
    @test = test
    @db = test ? TaskServer::Database.test_db : TaskServer::Database.db
  end

  def handle(body:)
    request = TaskServer::Request.load(body:)
    request.validate
    result = handle_method(method: request.requested_method)
    TaskServer::Response.success(request:, result:)
  rescue TaskServer::Error => e
    TaskServer::Response.error(request:, e:)
  end

  private

  attr_reader :db

  def tasks_store = @tasks_store ||= TaskServer::TasksStore.new(db:)
  def projects_store = @projects_store ||= TaskServer::ProjectsStore.new(db:)

  def handle_method(method:)
    case method
    when "server/discover"
      handle_server_discover
    when "tools/list"
      handle_tools_list
    end
  end

  def handle_server_discover
    complete_result({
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
    complete_result({
      tools: tools.map(&:metadata)
    })
  end

  def complete_result(details = {})
    {
      resultType: "complete",
      ttlMs: 0,
      cacheScope: "private",
      _meta: {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
    }.merge(details)
  end
end
