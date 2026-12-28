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

  # Values the tool refuses

  def test_an_empty_name_is_refused
    assert_refused "Name can't be blank.", name: ""
  end

  def test_a_name_of_only_spaces_is_refused
    assert_refused "Name can't be blank.", name: "  "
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

  # Arguments that don't fit the inputSchema

  def test_a_missing_name_is_refused
    assert_refused "Missing required argument: name."
  end

  def test_missing_arguments_are_treated_as_empty
    response = call_tool("create_project", id: 2)

    assert_tool_error "Missing required argument: name.", response, id: 2
    assert_empty projects.all
  end

  def test_a_name_that_is_not_a_string_is_refused
    assert_refused "name must be a string.", name: 5
  end

  def test_a_null_name_is_refused
    assert_refused "name must be a string.", name: nil
  end

  def test_an_argument_the_tool_does_not_have_is_refused
    assert_refused "Unknown argument: title. create_project takes name.",
      name: "Newsletter launch", title: "Newsletter launch"
  end

  private

  def assert_refused(text, **arguments)
    assert_tool_error text, call_tool("create_project", id: 2, arguments:), id: 2
    assert_empty projects.all
  end

  def create_project(name)
    call_tool("create_project", id: 2, arguments: {name:})
  end
end
