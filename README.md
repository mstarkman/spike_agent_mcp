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

- **Task server:** built and tested.
- **Agent:** design only. The `task_agent` folder doesn't exist yet.

## The task server

It speaks [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28), written by hand with Roda, Puma, Sequel and SQLite.

| Endpoint | Database | Tools |
| --- | --- | --- |
| `/mcp` | `tasks.db`, your real tasks | `list_projects`, `create_project`, `list_tasks`, `create_task`, `complete_task`, `delete_task` |
| `/mcp-test` | In memory, gone when the server stops | The same six, plus `clear_test_data` |

Set it up and start it from the root of this repo. You need [mise](https://mise.jdx.dev) and [just](https://just.systems):

```bash
mise install
(cd task_server && bundle install)
just db-migrate
just dev-server
```

Then connect Claude Code:

```bash
claude mcp add --transport http tasks http://127.0.0.1:9292/mcp
```

Run the tests with `just test`, and see every other command with `just`. The server has no sign-in, so keep it on `127.0.0.1`.

## Docs

| Doc | What's in it |
| --- | --- |
| [Task server](docs/task-server.md) | How the code works, the database and tools, setup, and a step-by-step guide to testing it |
| [Wire messages](docs/wire-messages.md) | Every HTTP request and response the task server handles, including every error |
| [Agent](docs/task-agent.md) | The agent loop, approval rules, setup, build order, and skills |
| [Testing](docs/testing.md) | How to test the agent: its loop, and whether a model does the job |

## Layout

```text
spike_agent_mcp/
  README.md
  docs/
    task-server.md
    wire-messages.md
    task-agent.md
    testing.md
  justfile         commands for the server and its database
  task_server/     built: Roda, Puma, Sequel, SQLite
  task_agent/      to build next: the anthropic and mcp gems
```

Each app has its own `Gemfile`. They share no code and only talk over HTTP.

## Build order

1. **[Task server](docs/task-server.md).** Built. Follow the [test guide](docs/task-server.md#test-everything-step-by-step) to try all of it, including from Claude Code.
2. **[Agent](docs/task-agent.md#build-order).** Build the loop, then approval, then the prompt.
3. **[Model comparison](docs/testing.md#comparing-models).** Add test mode, so you can check whether a different model still does the job.
4. **[Skills](docs/task-agent.md#phase-2-skills).** Teach the agent repeatable jobs, starting with planning a newsletter issue.

## What you need

- mise, which installs Ruby and watchexec, and just
- Claude Code, to try the server before the agent exists
- For the agent: a Claude API key, kept in 1Password, and the 1Password command-line tool (`op`)

## Running the agent

This works once the agent is built. With the server running in one terminal, run the agent in another:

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
