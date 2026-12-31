# spike_agent_mcp

A learning project: build an MCP server and an AI agent in Ruby, mostly by hand, to see how both work.

- **The task server** keeps a list of projects and tasks, and lets AI clients use it over HTTP through the Model Context Protocol (MCP).
- **The agent** asks what you want in your terminal, uses Claude to work out the steps, and makes the changes on the task server. It asks you before it completes or deletes anything.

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
- **Agent:** built and tested, with one [skill](docs/task-agent.md#skills) and a test mode for comparing models.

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

Run the server's tests with `just test`, and see every other command with `just`. The server has no sign-in, so keep it on `127.0.0.1`.

## The agent

It uses the `anthropic` and `mcp` gems, with the loop between Claude and the tools written by hand. It needs a Claude API key in 1Password. Point `task_agent/.env` to yours, then install the gems:

```bash
(cd task_agent && bundle install)
```

With `just dev-server` running in one terminal, use another for the agent:

| Command | What it does |
| --- | --- |
| `just dev-agent` | Runs the agent on your real tasks. It asks before it runs a destructive tool. |
| `just dev-agent --auto` | The same, but never asks |
| `just dev-agent-watch` | Runs it, restarting when the code or a skill changes |
| `just test-agent` | Runs its tests on `/mcp-test`, with scripted replies in place of Claude. Free. |
| `just dev-agent-test` | Runs 14 real requests on `/mcp-test`, three times each, and prints a scorecard. Costs money. |

Name the models to compare them:

```bash
just dev-agent-test claude-sonnet-5-6 claude-haiku-5-5
```

## Docs

| Doc | What's in it |
| --- | --- |
| [Task server](docs/task-server.md) | How the code works, the database and tools, setup, and a step-by-step guide to testing it |
| [Wire messages](docs/wire-messages.md) | Every HTTP request and response the task server handles, including every error |
| [Agent](docs/task-agent.md) | How the agent works: its loop, approval rules, setup, code, and skills |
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
  justfile         commands for the server, its database and the agent
  mise.toml        the Ruby and watchexec versions
  task_server/     Roda, Puma, Sequel, SQLite
  task_agent/
    agent.rb       the program you run
    lib/           the loop, tools, approval, skills and test mode
    skills/        one folder of instructions per skill
    test/          the agent's tests
```

Each app has its own `Gemfile`. They share no code and only talk over HTTP.

## Build order

1. **[Task server](docs/task-server.md).** Follow the [test guide](docs/task-server.md#test-everything-step-by-step) to try all of it, including from Claude Code.
2. **[Agent](docs/task-agent.md#build-order).** Built in small steps: the task tools, approval, the loop, its tests, and [skills](docs/task-agent.md#skills), starting with planning a newsletter issue.
3. **[Model comparison](docs/testing.md#comparing-models).** Test mode checks whether a different model still does the job.

## What you need

- mise, which installs Ruby and watchexec, and just
- Claude Code, if you want to use the server from there too
- For the agent: a Claude API key, kept in 1Password, and the 1Password command-line tool (`op`)
