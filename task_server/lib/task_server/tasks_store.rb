class TaskServer::TasksStore
  def initialize(db:)
    @db = db
    @tasks = @db[:tasks]
  end

  def all
    @tasks.all
  end

  def create(title:, due_on: nil)
    @tasks.returning.insert(title:, due_on:).first
  end
end
