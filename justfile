# Path is relative to task_server
db_url := 'sqlite://db/data/tasks.db'

# Open IRB with the app and everything in lib loaded
[working-directory: 'task_server']
console:
    bundle exec irb -r ./app -r ./lib/task_server

# Open a Sequel console on the tasks database
[working-directory: 'task_server']
db:
    bundle exec sequel -E {{db_url}}

# Apply pending migrations to the tasks database
[working-directory: 'task_server']
db-migrate:
    bundle exec sequel -m db/migrations {{db_url}}

# Undo the most recent migration on the tasks database
[working-directory: 'task_server']
db-rollback:
    bundle exec sequel -c 'Sequel.extension :migration; Sequel::Migrator.run(DB, "db/migrations", relative: -1)' {{db_url}}

# List all available recipes
[default]
default:
    @just --list

# Run the agent. Takes its options: just dev-agent --auto
[working-directory: 'task_agent']
dev-agent *args:
    op run --env-file=.env -- bundle exec ruby agent.rb {{args}}

# Test the agent with various models.
[working-directory: 'task_agent']
dev-agent-test *args:
    op run --env-file=.env -- bundle exec ruby agent.rb --test {{args}}

# Run the agent, restarting on code or skill changes. Takes its options: just dev-agent --auto
[working-directory: 'task_agent']
dev-agent-watch *args:
    watchexec --restart --exts rb,md --ignore 'test/**' -- op run --env-file=.env -- bundle exec ruby agent.rb {{args}}

# Start the MCP server on http://127.0.0.1:9292, restarting on code changes
[working-directory: 'task_server']
dev-server:
    watchexec --restart --exts rb,ru -- bundle exec puma -b tcp://127.0.0.1:9292

# Run every test, or one file: just test test/method_not_allowed_test.rb
[working-directory: 'task_server']
test *files:
    bundle exec ruby -e 'files = ARGV.empty? ? Dir["test/**/*_test.rb"] : ARGV.dup; ARGV.clear; files.each { |file| require File.expand_path(file) }' {{files}}

# Run the agent's tests. Needs dev-server running. Takes Minitest options: just test-agent -n /skill/
[working-directory: 'task_agent']
test-agent *args:
    bundle exec ruby test/agent_test.rb {{args}}

# Run the tests now, then again whenever a Ruby file changes. Takes a file, like test
[working-directory: 'task_server']
test-watch *files:
    watchexec --restart --exts rb,ru -- just test {{files}}
