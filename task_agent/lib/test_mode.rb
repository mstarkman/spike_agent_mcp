require "fileutils"
require "json"
require "stringio"
require_relative "approval"
require_relative "test_cases"

# Puts one or more models through every case and prints a scorecard.
class TestMode
  RUNS = Integer(ENV.fetch("RUNS", "3"))
  PRICES = { # dollars per million tokens: [input, output]
    "claude-sonnet-5-6" => [2.0, 10.0],
    "claude-haiku-5-5" => [0.10, 0.50]
  }.freeze

  # What's true once a request is done. calls has every tool call, in order.
  After = Struct.new(:projects, :tasks, :reply, :calls) do
    def count(tool) = calls.count { |call| call[:tool] == tool }

    def called?(tool) = count(tool) > 0

    # Did it list something in an earlier step than its first change? Calls in
    # the same step don't count, because it chose them all at once.
    def looked_first?
      look = calls.find { |call| call[:tool].start_with?("list_") }
      change = calls.find { |call| call[:tool].start_with?("create_", "complete_", "delete_") }
      change.nil? || (!look.nil? && look[:step] < change[:step])
    end
  end

  def initialize(new_agent, tools)
    @new_agent = new_agent
    @tools = tools
  end

  def run(models)
    results = models.product(TEST_CASES).flat_map do |model_id, test|
      Array.new(RUNS) { run_case(model_id, test).tap { |result| print result[:failed].empty? ? "." : "F" } }
    end
    print_scores(models, results)
    print_failures(results)
    save(results)
  end

  private

  def run_case(model_id, test)
    @tools.call!("clear_test_data")
    test[:setup]&.call(@tools)
    log = StringIO.new
    agent = @new_agent.call(approval: test.fetch(:approval, AlwaysYes).new, log: log, model_id: model_id)
    started = Time.now

    begin
      reply = agent.handle(test[:request])
      after = After.new(@tools.call!("list_projects"), @tools.call!("list_tasks", status: "all"), reply,
        steps_in(log).select { |step| step[:tool] })
      failed = test[:checks].reject { |_, check| check.call(after) }.keys
    rescue => e
      failed = ["stopped with an error: #{e.message}"]
    end

    steps = steps_in(log)
    {model: model_id, case: test[:name], failed: failed, reply: reply,
     seconds: Time.now - started, cost: cost(model_id, steps), steps: steps}
  end

  def steps_in(log) = log.string.lines.map { |line| JSON.parse(line, symbolize_names: true) }

  def cost(model_id, steps)
    input, output = PRICES[model_id]
    return unless input

    steps.filter_map { |step| step[:tokens] }.sum { |tokens| (tokens[0] * input + tokens[1] * output) / 1_000_000 }
  end

  def print_scores(models, results)
    puts "\n\n#{" " * 26}#{row(models)}"
    TEST_CASES.each do |test|
      puts test[:name].ljust(26) + row(models.map { |model_id|
        runs = results.select { |result| result[:model] == model_id && result[:case] == test[:name] }
        "#{runs.count { |run| run[:failed].empty? }}/#{RUNS}"
      })
    end

    by_model = models.map { |model_id| results.select { |result| result[:model] == model_id } }
    puts "average seconds".ljust(26) + row(by_model.map { |runs| (runs.sum { |run| run[:seconds] } / runs.size).round(1) })
    puts "total cost".ljust(26) + row(by_model.map { |runs|
      (runs.all? { |run| run[:cost] }) ? format("$%.3f", runs.sum { |run| run[:cost] }) : "no price set"
    })
  end

  def row(cells) = cells.map { |cell| cell.to_s.rjust(20) }.join

  def print_failures(results)
    failures = results.reject { |result| result[:failed].empty? }
    puts "\nFailures:" if failures.any?
    failures.map { |result| "#{result[:model]}, #{result[:case]}: #{result[:failed].join(", ")}" }
      .tally.each { |line, count| puts "  #{count}x #{line}" }
  end

  def save(results)
    FileUtils.mkdir_p("test-results")
    path = "test-results/#{Time.now.strftime("%Y%m%d-%H%M%S")}.jsonl"
    File.write(path, results.map { |result| JSON.generate(result) }.join("\n") + "\n")
    puts "\nEvery step is saved in #{path}"
  end
end
