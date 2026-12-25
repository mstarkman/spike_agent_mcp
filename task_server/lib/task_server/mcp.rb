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
    end
  end

  def handle_server_discover
    {
      resultType: "complete",
      supportedVersions: ["2026-07-28"],
      capabilities: {"tools" => {}},
      ttlMs: 0,
      cacheScope: "private",
      _meta: {"io.modelcontextprotocol/serverInfo" => {"name" => "tasks", "version" => "0.1.0"}}
    }
  end
end
