require_relative "test_helper"
require "json"

# The exchange in docs/wire-messages.md#list_projects
class ListProjectsTest < IntegrationTest
  def setup
    clear_test_database
  end

  def test_list_projects_returns_every_project_newest_first
    created_at = Time.new(2026, 12, 25, 8, 38, 48)
    newsletter_id = projects.insert(name: "Newsletter launch", created_at:)
    website_id = projects.insert(name: "Website redesign", created_at:)

    text = assert_tool_success call_tool("list_projects", id: 3, arguments: {}), id: 3

    assert_equal(
      [
        {"id" => website_id, "name" => "Website redesign", "created_at" => created_at.strftime("%F %T %z")},
        {"id" => newsletter_id, "name" => "Newsletter launch", "created_at" => created_at.strftime("%F %T %z")}
      ],
      JSON.parse(text)
    )
  end

  def test_list_projects_returns_an_empty_list_when_there_are_none
    text = assert_tool_success call_tool("list_projects", id: 3, arguments: {}), id: 3

    assert_equal "[]", text
  end

  def test_missing_arguments_are_treated_as_empty
    projects.insert(name: "Newsletter launch")

    text = assert_tool_success call_tool("list_projects", id: 3), id: 3

    assert_equal ["Newsletter launch"], JSON.parse(text).map { |project| project["name"] }
  end

  def test_list_projects_returns_only_the_newest_50
    51.times { |n| projects.insert(name: "Project #{n}") }

    text = assert_tool_success call_tool("list_projects", id: 3, arguments: {}), id: 3

    names = JSON.parse(text).map { |project| project["name"] }
    assert_equal 50, names.size
    assert_equal "Project 50", names.first
    assert_equal "Project 1", names.last # Project 0, the oldest, is left out
  end

  def test_any_argument_is_refused
    response = call_tool("list_projects", id: 3, arguments: {name: "Newsletter launch"})

    assert_tool_error "Unknown argument: name. list_projects takes no arguments.", response, id: 3
  end
end
