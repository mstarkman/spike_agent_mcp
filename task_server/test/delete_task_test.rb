require_relative "test_helper"
require "json"

# The exchange in docs/wire-messages.md#delete_task, plus its tool errors
class DeleteTaskTest < IntegrationTest
  def setup
    clear_test_database
  end

  def test_delete_task_deletes_the_task_and_returns_it_as_it_was
    created_at = Time.new(2026, 12, 25, 8, 38, 48)
    completed_at = Time.new(2026, 12, 25, 9, 12, 3)
    project_id = projects.insert(name: "Newsletter launch")
    parent_id = tasks.insert(title: "Choose an email platform", project_id:)
    id = tasks.insert(title: "Compare three platforms", due_on: "2027-01-05", project_id:, parent_id:,
      completed_at:, created_at:)

    assert_equal(
      {
        "id" => id,
        "project_id" => project_id,
        "parent_id" => parent_id,
        "title" => "Compare three platforms",
        "due_on" => "2027-01-05",
        "completed_at" => completed_at.strftime("%F %T %z"),
        "created_at" => created_at.strftime("%F %T %z")
      },
      delete_task(id)
    )
    assert_equal ["Choose an email platform"], tasks.select_map(:title)
    assert_equal ["Newsletter launch"], projects.select_map(:name)
  end

  def test_a_parent_can_be_deleted_once_its_subtasks_are
    parent_id = tasks.insert(title: "Choose an email platform")
    subtask_id = tasks.insert(title: "Compare three platforms", parent_id:)

    delete_task(subtask_id)
    delete_task(parent_id)

    assert_empty tasks.all
  end

  # Calls the tool refuses

  def test_a_task_with_subtasks_is_refused
    parent_id = tasks.insert(title: "Choose an email platform")
    tasks.insert(title: "Compare three platforms", parent_id:)

    response = call_tool("delete_task", id: 8, arguments: {id: parent_id})

    assert_tool_error "Task #{parent_id} has subtasks. Delete those first.", response, id: 8
    assert_equal ["Choose an email platform", "Compare three platforms"], tasks.order(:id).select_map(:title)
  end

  def test_deleting_a_task_again_is_refused
    id = tasks.insert(title: "Learn MCP")
    delete_task(id)

    response = call_tool("delete_task", id: 8, arguments: {id:})

    assert_tool_error "No task with id #{id}. Call list_tasks to see valid ids.", response, id: 8
  end

  def test_an_unknown_id_is_refused
    assert_refused("No task with id 99. Call list_tasks to see valid ids.") { {id: 99} }
  end

  def test_a_missing_id_is_refused
    assert_refused("Missing required argument: id.") { {} }
  end

  def test_missing_arguments_are_treated_as_empty
    response = call_tool("delete_task", id: 8)

    assert_tool_error "Missing required argument: id.", response, id: 8
  end

  # The id is real, so SQLite would accept it as a string.
  def test_an_id_that_is_not_an_integer_is_refused
    assert_refused("id must be an integer.") { |id| {id: id.to_s} }
  end

  def test_a_null_id_is_refused
    assert_refused("id must be an integer.") { {id: nil} }
  end

  def test_an_argument_the_tool_does_not_have_is_refused
    assert_refused("Unknown argument: title. delete_task takes id.") { |id| {id:, title: "Learn MCP"} }
  end

  private

  def delete_task(id)
    JSON.parse(assert_tool_success(call_tool("delete_task", id: 8, arguments: {id:}), id: 8))
  end

  # The block gets a real task's id and returns the arguments to send. The task
  # must still be there afterwards.
  def assert_refused(text)
    id = tasks.insert(id: 1, title: "Learn MCP")

    assert_tool_error text, call_tool("delete_task", id: 8, arguments: yield(id)), id: 8
    assert_equal ["Learn MCP"], tasks.select_map(:title)
  end
end
