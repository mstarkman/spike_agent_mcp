# List all available recipes
default:
    @just --list

# Start the MCP server on http://127.0.0.1:9292, restarting on code changes
[working-directory: 'task_server']
dev-server:
    watchexec --restart --exts rb,ru -- bundle exec puma -b tcp://127.0.0.1:9292
