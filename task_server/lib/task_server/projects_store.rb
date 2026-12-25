class TaskServer::ProjectsStore
  def initialize(db:)
    @db = db
    @projects = @db[:projects]
  end

  def all
    @projects.all
  end

  def create(name:)
    @projects.returning.insert(name:).first
  end
end
