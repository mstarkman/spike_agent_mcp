require_relative "test_helper"
require "date"
require "json"

# The exchange in docs/wire-messages.md#list_tasks, and the table under it
class ListTasksTest < IntegrationTest
  def setup
    clear_test_database
  end

  def test_list_tasks_returns_a_projects_tasks_soonest_due_first
    created_at = Time.new(2026, 12, 25, 8, 38, 48)
    project_id = projects.insert(name: "Newsletter launch")
    parent_id = tasks.insert(title: "Choose an email platform", due_on: "2027-01-08", project_id:, created_at:)
    subtask_id = tasks.insert(title: "Compare three platforms", due_on: "2027-01-05", project_id:, parent_id:, created_at:)
    tasks.insert(title: "Learn MCP", due_on: "2027-01-01")

    assert_equal(
      [
        {
          "id" => subtask_id,
          "project_id" => project_id,
          "parent_id" => parent_id,
          "title" => "Compare three platforms",
          "due_on" => "2027-01-05",
          "completed_at" => nil,
          "created_at" => created_at.strftime("%F %T %z")
        },
        {
          "id" => parent_id,
          "project_id" => project_id,
          "parent_id" => nil,
          "title" => "Choose an email platform",
          "due_on" => "2027-01-08",
          "completed_at" => nil,
          "created_at" => created_at.strftime("%F %T %z")
        }
      ],
      list_tasks(project_id:)
    )
  end

  # Status

  def test_only_open_tasks_are_returned_by_default
    insert_open_and_done

    assert_equal ["Open task"], titles
  end

  def test_missing_arguments_are_treated_as_empty
    insert_open_and_done

    text = assert_tool_success call_tool("list_tasks", id: 6), id: 6

    assert_equal ["Open task"], JSON.parse(text).map { |task| task["title"] }
  end

  def test_status_open_returns_open_tasks
    insert_open_and_done

    assert_equal ["Open task"], titles(status: "open")
  end

  def test_status_done_returns_finished_tasks
    completed_at = insert_open_and_done

    list = list_tasks(status: "done")

    assert_equal ["Done task"], list.map { |task| task["title"] }
    assert_equal completed_at.strftime("%F %T %z"), list.first["completed_at"]
  end

  def test_status_all_returns_both
    insert_open_and_done

    assert_equal ["Done task", "Open task"], titles(status: "all").sort
  end

  # Filters

  def test_id_returns_a_list_with_that_one_task
    id = tasks.insert(title: "Learn MCP")
    tasks.insert(title: "Write the agent")

    assert_equal ["Learn MCP"], titles(id:)
  end

  def test_id_finds_a_finished_task_when_status_is_all
    id = tasks.insert(title: "Learn MCP", completed_at: Time.now)
    tasks.insert(title: "Write the agent")

    assert_equal ["Learn MCP"], titles(id:, status: "all")
  end

  def test_parent_id_returns_that_tasks_open_subtasks
    parent_id = tasks.insert(title: "Choose an email platform")
    tasks.insert(title: "Compare three platforms", parent_id:)
    tasks.insert(title: "Ask for prices", parent_id:, completed_at: Time.now)

    assert_equal ["Compare three platforms"], titles(parent_id:)
  end

  def test_filters_are_combined
    project_id = projects.insert(name: "Newsletter launch")
    tasks.insert(title: "Open, in the project", project_id:)
    tasks.insert(title: "Done, in the project", project_id:, completed_at: Time.now)
    tasks.insert(title: "Done, not in the project", completed_at: Time.now)

    assert_equal ["Done, in the project"], titles(project_id:, status: "done")
  end

  def test_a_filter_that_matches_nothing_returns_an_empty_list
    tasks.insert(id: 1, title: "Learn MCP")

    text = assert_tool_success call_tool("list_tasks", id: 6, arguments: {id: 99}), id: 6

    assert_equal "[]", text
  end

  # Order and limit

  def test_tasks_with_no_due_date_come_last
    tasks.insert(title: "No date")
    tasks.insert(title: "Later", due_on: "2027-01-08")
    tasks.insert(title: "Sooner", due_on: "2027-01-05")

    assert_equal ["Sooner", "Later", "No date"], titles
  end

  # Added latest due first, so the one left out isn't just the last one added.
  def test_list_tasks_returns_only_the_50_due_soonest
    first_day = Date.new(2027, 1, 1)
    50.downto(0) { |n| tasks.insert(title: "Task #{n}", due_on: (first_day + n).iso8601) }

    assert_equal (0..49).map { |n| "Task #{n}" }, titles
  end

  private

  def list_tasks(**arguments)
    JSON.parse(assert_tool_success(call_tool("list_tasks", id: 6, arguments:), id: 6))
  end

  def titles(**arguments)
    list_tasks(**arguments).map { |task| task["title"] }
  end

  # Returns when the done one was finished.
  def insert_open_and_done
    completed_at = Time.new(2026, 12, 26, 9, 0, 0)
    tasks.insert(title: "Open task")
    tasks.insert(title: "Done task", completed_at:)
    completed_at
  end
end
