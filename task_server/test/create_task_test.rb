require_relative "test_helper"
require "json"

# The exchanges in docs/wire-messages.md#create_task, plus its tool errors
class CreateTaskTest < IntegrationTest
  BLANK_TITLE = "Title can't be blank."
  BAD_DATE = "due_on must be a real date like 2027-01-05."

  def setup
    clear_test_database
  end

  # Tasks that get created

  def test_create_task_saves_the_task_and_returns_it
    project_id = projects.insert(name: "Newsletter launch")

    task = create_task(title: "Choose an email platform", due_on: "2027-01-08", project_id:)

    assert_equal %w[id project_id parent_id title due_on completed_at created_at], task.keys
    assert_match(/\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4}\z/, task["created_at"])
    assert_equal(
      {
        "id" => tasks.get(:id),
        "project_id" => project_id,
        "parent_id" => nil,
        "title" => "Choose an email platform",
        "due_on" => "2027-01-08",
        "completed_at" => nil
      },
      task.except("created_at")
    )
    assert_equal(
      [{project_id:, parent_id: nil, title: "Choose an email platform", due_on: "2027-01-08", completed_at: nil}],
      tasks.select(:project_id, :parent_id, :title, :due_on, :completed_at).all
    )
  end

  def test_only_title_is_required
    task = create_task(title: "Learn MCP")

    assert_equal "Learn MCP", task["title"]
    assert_equal [nil, nil, nil], task.values_at("project_id", "parent_id", "due_on")
    assert_equal ["Learn MCP"], tasks.select_map(:title)
  end

  def test_a_subtask_gets_its_parents_project
    project_id = projects.insert(name: "Newsletter launch")
    parent_id = tasks.insert(title: "Choose an email platform", project_id:)

    task = create_task(title: "Compare three platforms", due_on: "2027-01-05", parent_id:)

    assert_equal [parent_id, project_id], task.values_at("parent_id", "project_id")
    assert_equal [parent_id, project_id], tasks.where(id: task["id"]).get([:parent_id, :project_id])
  end

  def test_a_subtask_gets_its_parents_project_even_when_sent_another
    project_id = projects.insert(name: "Newsletter launch")
    other_project_id = projects.insert(name: "Website redesign")
    parent_id = tasks.insert(title: "Choose an email platform", project_id:)

    task = create_task(title: "Compare three platforms", parent_id:, project_id: other_project_id)

    assert_equal project_id, task["project_id"]
    assert_equal project_id, tasks.where(id: task["id"]).get(:project_id)
  end

  def test_a_subtask_has_no_project_when_its_parent_has_none
    project_id = projects.insert(name: "Newsletter launch")
    parent_id = tasks.insert(title: "Learn MCP")

    task = create_task(title: "Read the spec", parent_id:, project_id:)

    assert_nil task["project_id"]
    assert_nil tasks.where(id: task["id"]).get(:project_id)
  end

  # Values the tool refuses

  def test_an_empty_title_is_refused
    assert_refused BLANK_TITLE, title: ""
  end

  def test_a_title_of_only_spaces_is_refused
    assert_refused BLANK_TITLE, title: "  "
  end

  def test_a_due_on_that_is_not_a_date_is_refused
    assert_refused BAD_DATE, title: "Learn MCP", due_on: "friday"
  end

  def test_a_due_on_that_is_not_on_the_calendar_is_refused
    assert_refused BAD_DATE, title: "Learn MCP", due_on: "2027-02-30"
  end

  def test_an_unknown_project_is_refused
    assert_refused "No project with id 99. Call list_projects to see valid ids.", title: "Learn MCP", project_id: 99
  end

  def test_an_unknown_parent_is_refused
    assert_refused "No task with id 99. Call list_tasks to see valid ids.", title: "Learn MCP", parent_id: 99
  end

  # Arguments that don't fit the inputSchema

  def test_a_missing_title_is_refused
    assert_refused "Missing required argument: title.", due_on: "2027-01-05"
  end

  def test_missing_arguments_are_treated_as_empty
    response = call_tool("create_task", id: 4)

    assert_tool_error "Missing required argument: title.", response, id: 4
    assert_empty tasks.all
  end

  def test_a_title_that_is_not_a_string_is_refused
    assert_refused "title must be a string.", title: 5
  end

  def test_a_null_title_is_refused
    assert_refused "title must be a string.", title: nil
  end

  def test_a_due_on_that_is_not_a_string_is_refused
    assert_refused "due_on must be a string.", title: "Learn MCP", due_on: 20270105
  end

  def test_a_null_due_on_is_refused
    assert_refused "due_on must be a string.", title: "Learn MCP", due_on: nil
  end

  # The id is real, so SQLite would accept it as a string.
  def test_a_project_id_that_is_not_an_integer_is_refused
    project_id = projects.insert(name: "Newsletter launch")

    assert_refused "project_id must be an integer.", title: "Learn MCP", project_id: project_id.to_s
  end

  def test_a_null_project_id_is_refused
    assert_refused "project_id must be an integer.", title: "Learn MCP", project_id: nil
  end

  # The id is real, so SQLite would accept it as a string.
  def test_a_parent_id_that_is_not_an_integer_is_refused
    parent_id = tasks.insert(title: "Choose an email platform")

    response = call_tool("create_task", id: 4, arguments: {title: "Learn MCP", parent_id: parent_id.to_s})

    assert_tool_error "parent_id must be an integer.", response, id: 4
    assert_equal ["Choose an email platform"], tasks.select_map(:title)
  end

  def test_a_null_parent_id_is_refused
    assert_refused "parent_id must be an integer.", title: "Learn MCP", parent_id: nil
  end

  def test_an_argument_the_tool_does_not_have_is_refused
    assert_refused(
      "Unknown argument: due. create_task takes title, due_on, project_id, parent_id.",
      title: "Learn MCP", due: "2027-01-05"
    )
  end

  private

  def create_task(**arguments)
    JSON.parse(assert_tool_success(call_tool("create_task", id: 4, arguments:), id: 4))
  end

  def assert_refused(text, **arguments)
    assert_tool_error text, call_tool("create_task", id: 4, arguments:), id: 4
    assert_empty tasks.all
  end
end
