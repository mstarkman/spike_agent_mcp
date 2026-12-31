require "minitest/autorun"
require "open3"
require "tmpdir"
require_relative "../lib/task_tools"
require_relative "scripted_claude"

# Every test runs the real agent.rb against the real task server. Only Claude is scripted.
class AgentTest < Minitest::Test
  AGENT = File.expand_path("../agent.rb", __dir__)
  USE_TEST_ENDPOINT = File.expand_path("use_test_endpoint.rb", __dir__)
  TASKS_URL = ENV.fetch("TASKS_URL", "http://127.0.0.1:9292/mcp-test")

  def setup
    @server = TaskTools.new(TASKS_URL)
    @server.call!("clear_test_data") # ids start at 1 again
  end

  def test_every_tool_call_gets_an_answer
    run_agent(["Add two tasks"], [
      ScriptedClaude.tools(["create_task", {title: "One"}], ["create_task", {title: "Two"}]),
      ScriptedClaude.text("Done")
    ])

    assert_equal ["One", "Two"], titles
    assert_equal ["toolu_0", "toolu_1"], results_sent.map { |result| result[:tool_use_id] }
  end

  def test_a_refused_call_never_reaches_the_server
    @server.call!("create_task", title: "Keep me")
    run_agent(["Delete it", "n", "I still need it"], [
      ScriptedClaude.tools(["delete_task", {id: 1}]),
      ScriptedClaude.text("OK")
    ])

    assert_equal ["Keep me"], titles
    assert results_sent.first[:is_error]
    assert_includes results_sent.first[:content], "I still need it"
  end

  def test_a_tool_that_only_adds_runs_without_asking
    output = run_agent(["Add a task"], [
      ScriptedClaude.tools(["create_task", {title: "New"}]),
      ScriptedClaude.text("Done")
    ])

    assert_equal ["New"], titles
    refute_includes output, "Allow?"
  end

  def test_the_approval_prompt_shows_the_title
    @server.call!("create_task", title: "Pick a topic")
    output = run_agent(["Finish it", "y"], [
      ScriptedClaude.tools(["complete_task", {id: 1}]),
      ScriptedClaude.text("Done")
    ])

    assert_includes output, 'complete_task "Pick a topic"'
    assert @server.call!("list_tasks", status: "all").first[:completed_at]
  end

  def test_auto_mode_never_asks
    @server.call!("create_task", title: "Old")
    output = run_agent(["Delete it"], [
      ScriptedClaude.tools(["delete_task", {id: 1}]),
      ScriptedClaude.text("Done")
    ], "--auto")

    assert_empty titles
    refute_includes output, "Allow?"
  end

  def test_claude_cannot_clear_the_test_data
    @server.call!("create_task", title: "Still here")
    run_agent(["Clear everything"], [
      ScriptedClaude.tools(["clear_test_data", {}]),
      ScriptedClaude.text("I can't")
    ], "--auto")

    assert_equal ["Still here"], titles
    refute_includes @requests.first[:tools].map { |tool| tool[:name] }, "clear_test_data"
  end

  def test_the_loop_stops_at_the_step_limit
    output = run_agent(["Go around forever"], [ScriptedClaude.tools(["list_tasks", {}])])

    assert_equal 10, @requests.size
    assert_includes output, "Stopped after 10 steps"
  end

  def test_it_remembers_the_last_request
    run_agent(["First request", "Second request"], [ScriptedClaude.text("One"), ScriptedClaude.text("Two")])

    assert_includes @requests.last[:messages].to_s, "First request"
  end

  def test_a_failed_request_is_forgotten
    output = run_agent(["First request", "Second request"], [
      ScriptedClaude.text("Cut o", stop_reason: "max_tokens"),
      ScriptedClaude.text("Fine")
    ])

    assert_includes output, "That didn't finish"
    refute_includes @requests.last[:messages].to_s, "First request"
  end

  def test_claude_sees_what_a_skill_is_for_but_not_its_instructions
    run_agent(["Hello"], [ScriptedClaude.text("Hi")])

    skill_tool = @requests.first[:tools].find { |tool| tool[:name] == "load_skill" }
    assert_includes skill_tool[:description], "Plans every task for one newsletter issue"
    refute_includes @requests.first.to_s, "Pick the main topic"
  end

  def test_loading_a_skill_sends_its_instructions_without_asking
    output = run_agent(["Plan the newsletter"], [
      ScriptedClaude.tools(["load_skill", {name: "newsletter-issue"}]),
      ScriptedClaude.text("When do you send it?")
    ])

    assert_includes results_sent.first[:content], "Pick the main topic"
    refute_includes output, "Allow?"
  end

  def test_an_unknown_skill_is_an_error_claude_can_read
    output = run_agent(["Do the thing"], [
      ScriptedClaude.tools(["load_skill", {name: "made-up"}]),
      ScriptedClaude.text("There's no skill for that")
    ])

    assert results_sent.first[:is_error]
    assert_includes output, "There's no skill for that"
  end

  private

  # Types each line into the agent, then exits. Returns everything it printed.
  def run_agent(typed, replies, *options)
    claude = ScriptedClaude.new(replies)
    settings = {"ANTHROPIC_BASE_URL" => claude.url, "ANTHROPIC_API_KEY" => "not-a-real-key", "TASKS_URL" => TASKS_URL}
    Dir.mktmpdir do |folder| # keeps these runs out of your agent.log
      output, = Open3.capture2e(settings, "ruby", "-r", USE_TEST_ENDPOINT, AGENT, *options,
        stdin_data: [*typed, "exit"].join("\n"), chdir: folder)
      @requests = claude.requests
      output
    end
  ensure
    claude&.stop
  end

  # The tool results in the last request to Claude.
  def results_sent = @requests.last[:messages].last[:content]

  def titles = @server.call!("list_tasks", status: "all").map { |task| task[:title] }
end
