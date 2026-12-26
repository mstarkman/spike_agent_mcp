require_relative "test_helper"
require "json"

# The exchanges in docs/wire-messages.md#create_project and #tool-errors
class CreateProjectTest < IntegrationTest
  def setup
    clear_test_database
  end

  def test_create_project_saves_the_project_and_returns_it
    text = assert_tool_success create_project("Newsletter launch"), id: 2

    assert_equal ["Newsletter launch"], projects.select_map(:name)

    project = JSON.parse(text)
    assert_equal %w[id name created_at], project.keys
    assert_equal projects.get(:id), project["id"]
    assert_equal "Newsletter launch", project["name"]
    assert_match(/\A\d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4}\z/, project["created_at"])
  end

  def test_a_blank_name_is_refused
    response = create_project("  ")

    assert_tool_error "Name can't be blank.", response, id: 2
    assert_empty projects.select_map(:name)
  end

  def test_a_name_that_differs_only_by_case_is_refused
    projects.insert(name: "Newsletter launch")

    response = create_project("newsletter LAUNCH")

    assert_tool_error(
      'A project named "newsletter LAUNCH" already exists. Call list_projects to find its id.',
      response, id: 2
    )
    assert_equal ["Newsletter launch"], projects.select_map(:name)
  end

  private

  def create_project(name)
    call_tool("create_project", id: 2, arguments: {name:})
  end
end
