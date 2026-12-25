# spike_agent_mcp

A learning project: build an MCP server and an AI agent in Ruby, mostly by hand, to see how both work.

- **The task server** keeps a list of projects and tasks, and lets AI clients use it over HTTP through the Model Context Protocol (MCP).
- **The agent** asks what you want in your terminal, uses Claude to work out the steps, and makes the changes on the task server once you approve them.

```mermaid
flowchart LR
    you["You<br/>in the terminal"] --> agent["task_agent"]
    agent <--> claude["Claude API"]
    agent -- MCP over HTTP --> server["task_server"]
    code["Claude Code"] -- MCP over HTTP --> server
    server --> db[("SQLite")]
```

## Status

Design only. The `task_server` and `task_agent` folders don't exist yet. Each design has the commands that create them.

## Docs

| Doc | What's in it |
| --- | --- |
| [Task server](docs/task-server.md) | The protocol, database, tools, test endpoint, setup and build order |
| [Wire messages](docs/wire-messages.md) | Every HTTP request and response the task server handles, including every error |
| [Agent](docs/task-agent.md) | The agent loop, approval rules, setup, build order, and skills |
| [Testing](docs/testing.md) | Tests for the server and the agent, comparing models, and the full test code |

## Layout

```text
spike_agent_mcp/
  README.md
  docs/
    task-server.md
    wire-messages.md
    task-agent.md
    testing.md
  task_server/     to build first: Roda, Puma, Sequel, SQLite
  task_agent/      to build second: the anthropic and mcp gems
```

Each app has its own `Gemfile`. They share no code and only talk over HTTP.

## Build order

1. **[Task server](docs/task-server.md#build-order).** Finish it and use it from Claude Code.
2. **[Agent](docs/task-agent.md#build-order).** Build the loop, then approval, then the prompt.
3. **[Model comparison](docs/testing.md#comparing-models).** Add test mode, so you can check whether a different model still does the job.
4. **[Skills](docs/task-agent.md#phase-2-skills).** Teach the agent repeatable jobs, starting with planning a newsletter issue.

## What you need

- Ruby 3.2 or newer
- Claude Code, to try the server before the agent exists
- For the agent: a Claude API key, kept in 1Password, and the 1Password command-line tool (`op`)

## Running it

These work once both apps are built.

Start the server in one terminal:

```bash
cd task_server
bundle exec puma -b tcp://127.0.0.1:9292
```

Run the agent in another:

```bash
cd task_agent
op run --env-file=.env -- bundle exec ruby agent.rb
```

Add `--auto` to let it run destructive tools without asking:

```bash
op run --env-file=.env -- bundle exec ruby agent.rb --auto
```

Compare two models:

```bash
op run --env-file=.env -- bundle exec ruby agent.rb --test claude-sonnet-5-6 claude-haiku-5-5
```

The server has no sign-in, so keep it on `127.0.0.1`.
