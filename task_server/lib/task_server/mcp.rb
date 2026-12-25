class TaskServer::Mcp
  def initialize(test: false)
    @test = test
    @db = test ? TaskServer::Database.test_db : TaskServer::Database.db
  end

  def handle
    "I did it! #{@test}"
  end

  private

  attr_reader :db

  def tasks_store = @tasks_store ||= TaskServer::TasksStore.new(db:)
  def projects_store = @projects_store ||= TaskServer::ProjectsStore.new(db:)
end
