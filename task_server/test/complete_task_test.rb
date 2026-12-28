require_relative "test_helper"
require "json"

# The exchange in docs/wire-messages.md#complete_task, plus its tool errors
class CompleteTaskTest < IntegrationTest
  def setup
    clear_test_database
  end

  def test_complete_task_marks_the_task_done_and_returns_it
    created_at = Time.new(2026, 12, 25, 8, 38, 48)
    project_id = projects.insert(name: "Newsletter launch")
    parent_id = tasks.insert(title: "Choose an email platform", project_id:)
    id = tasks.insert(title: "Compare three platforms", due_on: "2027-01-05", project_id:, parent_id:, created_at:)

    before = Time.now.floor
    task = complete_task(id)
    after = Time.now

    assert_equal(
      {
        "id" => id,
        "project_id" => project_id,
        "parent_id" => parent_id,
        "title" => "Compare three platforms",
        "due_on" => "2027-01-05",
        "created_at" => created_at.strftime("%F %T %z")
      },
      task.except("completed_at")
    )
    assert_match(/\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4}\z/, task["completed_at"])
    assert_includes before..after, Time.new(task["completed_at"])
    assert_includes before..after, tasks.where(id:).get(:completed_at)
  end

  def test_other_tasks_stay_open
    parent_id = tasks.insert(title: "Choose an email platform")
    id = tasks.insert(title: "Compare three platforms", parent_id:)
    tasks.insert(title: "Ask for prices", parent_id: id)

    complete_task(id)

    assert_equal ["Compare three platforms"], tasks.exclude(completed_at: nil).select_map(:title)
  end

  def test_completing_a_task_again_keeps_the_original_time
    completed_at = Time.new(2026, 12, 25, 9, 12, 3)
    id = tasks.insert(title: "Learn MCP", completed_at:)

    task = complete_task(id)

    assert_equal completed_at.strftime("%F %T %z"), task["completed_at"]
    assert_equal completed_at, tasks.where(id:).get(:completed_at)
  end

  # Arguments the tool refuses

  def test_an_unknown_id_is_refused
    assert_refused("No task with id 99. Call list_tasks to see valid ids.") { {id: 99} }
  end

  def test_a_missing_id_is_refused
    assert_refused("Missing required argument: id.") { {} }
  end

  def test_missing_arguments_are_treated_as_empty
    response = call_tool("complete_task", id: 7)

    assert_tool_error "Missing required argument: id.", response, id: 7
  end

  # The id is real, so SQLite would accept it as a string.
  def test_an_id_that_is_not_an_integer_is_refused
    assert_refused("id must be an integer.") { |id| {id: id.to_s} }
  end

  def test_a_null_id_is_refused
    assert_refused("id must be an integer.") { {id: nil} }
  end

  def test_an_argument_the_tool_does_not_have_is_refused
    assert_refused("Unknown argument: title. complete_task takes id.") { |id| {id:, title: "Learn MCP"} }
  end

  private

  def complete_task(id)
    JSON.parse(assert_tool_success(call_tool("complete_task", id: 7, arguments: {id:}), id: 7))
  end

  # The block gets a real task's id and returns the arguments to send. The task
  # must still be open afterwards.
  def assert_refused(text)
    id = tasks.insert(id: 1, title: "Learn MCP")

    assert_tool_error text, call_tool("complete_task", id: 7, arguments: yield(id)), id: 7
    assert_equal [{title: "Learn MCP", completed_at: nil}], tasks.select(:title, :completed_at).all
  end
end
