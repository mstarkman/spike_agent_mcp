class TaskServer::ProjectsStore
  def initialize(db:)
    @db = db
    @projects = @db[:projects]
  end

  def all
    @projects.reverse(:id).limit(50).all
  end

  def find(id:)
    @projects.first!(id:)
  rescue Sequel::NoMatchingRow
    raise TaskServer::ToolError, "No project with id #{id}. Call list_projects to see valid ids."
  end

  def create(name:)
    @projects.returning.insert(name:).first
  rescue Sequel::CheckConstraintViolation
    raise TaskServer::ToolError, "Name can't be blank."
  rescue Sequel::UniqueConstraintViolation
    raise TaskServer::ToolError, %(A project named "#{name}" already exists. Call list_projects to find its id.)
  end

  # Also makes new ids start at 1 again, like TasksStore#clear.
  def clear
    @projects.delete
    @db[:sqlite_sequence].where(name: "projects").delete
  end
end
