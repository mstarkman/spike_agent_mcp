class TaskServer::TasksStore
  def initialize(db:)
    @db = db
    @tasks = @db[:tasks]
  end

  def all(status: "open", **filters)
    tasks = @tasks.where(filters)

    tasks = case status
    when "open" then tasks.where(completed_at: nil)
    when "done" then tasks.exclude(completed_at: nil)
    when "all" then tasks
    else raise TaskServer::ToolError, %(status must be open, done or all, not "#{status}".)
    end

    query = tasks.order(Sequel.asc(:due_on, nulls: :last), :id).limit(50)

    # pp query.sql

    query.all
  end

  def find(id:)
    @tasks.first!(id:)
  rescue Sequel::NoMatchingRow
    raise TaskServer::ToolError, "No task with id #{id}. Call list_tasks to see valid ids."
  end

  def create(title:, due_on: nil, project_id: nil, parent_id: nil)
    project_id = find(id: parent_id)[:project_id] if parent_id

    @tasks.returning.insert(title:, due_on:, project_id:, parent_id:).first
  rescue Sequel::CheckConstraintViolation => e
    message = if /due_on/.match?(e.message)
      "due_on must be a real date like 2027-01-05."
    else
      "Title can't be blank."
    end

    raise TaskServer::ToolError, message
  end

  # A task that's already done keeps its original completed_at.
  def complete(id:)
    @tasks.where(id:, completed_at: nil).update(completed_at: Time.now)

    find(id:)
  end

  def delete(id:)
    task = find(id:)
    @tasks.where(id:).delete

    task
  rescue Sequel::ForeignKeyConstraintViolation
    raise TaskServer::ToolError, "Task #{id} has subtasks. Delete those first."
  end

  # SQLite keeps the last id it used in sqlite_sequence. Deleting that row makes
  # new ids start at 1 again.
  def clear
    @tasks.delete
    @db[:sqlite_sequence].where(name: "tasks").delete
  end
end
