class TaskServer::ProjectsStore
  def initialize(db:)
    @db = db
    @projects = @db[:projects]
  end

  def all
    @projects.reverse(:id).limit(50).all
  end

  def create(name:)
    @projects.returning.insert(name:).first
  rescue Sequel::CheckConstraintViolation
    raise TaskServer::ToolError, "Name can't be blank."
  rescue Sequel::UniqueConstraintViolation
    raise TaskServer::ToolError, %(A project named "#{name}" already exists. Call list_projects to find its id.)
  end
end
