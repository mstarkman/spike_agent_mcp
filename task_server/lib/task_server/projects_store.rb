class TaskServer::ProjectsStore
  def initialize(db:)
    @db = db
    @projects = @db[:projects]
  end

  def all
    @projects.all
  end

  def create(name:)
    puts @projects.inspect
    @projects.insert(name:)
  end
end
