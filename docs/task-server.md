# Ruby MCP task server: design

December 24, 2026

Part of [spike_agent_mcp](../README.md). Next: the [agent design](task-agent.md).

## Goal

Build a small task server in Ruby that Claude can call over HTTP on your own computer, and understand every message that passes between them. The task list is the excuse. The protocol is the lesson.

**In scope:** one local HTTP server, one SQLite file, six tools, and Claude Code as the client.

**Left out for now:** RubyLLM, your own agent, sign-in, hosting on Coolify, and any link to Pinecone.

## Approaches

Recommended: write the protocol by hand first, then add the gem version beside it. The hand-written handler is about 70 lines, so skipping the gem costs little.

| Approach | What you learn | What it costs |
| --- | --- | --- |
| By hand, then the gem (recommended) | What each message does, then what the gem saves you | You write the tool definitions twice |
| Gem only | How to define good tools | The protocol stays hidden |
| By hand only | The protocol | No input checking, and only the 2025-11-25 version of MCP |

Decisions that follow:

- **HTTP on localhost.** Decided. It matches how a shared server at work would run.
- **Roda for routing.** There is one real endpoint, so a small router is enough. The gem’s HTTP server is a Rack app, so it mounts inside Roda. Sinatra would also work.
- **Sequel for the database.** It connects in one line, has migrations built in, and comes from Roda’s author.
- **Puma as the web server.** It runs several threads, and Sequel handles sharing the database between them.
- **Plain JSON replies, no streaming.** MCP lets a server [answer with a single JSON object](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#sending-messages-to-the-server). These tools finish instantly, so streaming adds nothing.

## Structure

Protocol code and task code stay apart, so you can swap one without touching the other.

```mermaid
flowchart LR
    claude["Claude Code<br/>sends HTTP POST"]
    agent["Your agent<br/>in test mode"]
    subgraph app["Roda app on 127.0.0.1:9292"]
        hand["/mcp<br/>by hand, build this first"]
        gem["/mcp-gem<br/>the MCP gem, second"]
        test["/mcp-test<br/>by hand, plus clear_test_data"]
    end
    store["TaskStore<br/>queries, via Sequel"]
    real[("tasks.db<br/>your real tasks")]
    memory[("test database<br/>in memory")]
    claude --> hand
    claude --> gem
    agent --> test
    hand --> store
    gem --> store
    store --> real
    test --> teststore["TaskStore<br/>a second copy"]
    teststore --> memory
```

| File | Job |
| --- | --- |
| `config.ru` | Starts the app under Puma |
| `app.rb` | Roda routes and the [local-only check](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#security-warning) |
| `lib/mcp_by_hand.rb` | Reads MCP messages and builds replies; knows nothing about Roda |
| `lib/tools.rb` | The same six tools as gem classes |
| `lib/database.rb` | Connects to your real database and builds the test one |
| `lib/task_store.rb` | All database queries; knows nothing about MCP |
| `db/migrations/` | One numbered file per database change |
| `test/task_store_test.rb` | Minitest tests for the store |

## Set up the project

Get a plain web app running before you write any MCP code. You need Ruby 3.2 or newer, which is the oldest version the `sqlite3` gem accepts.

1. From the root of this repo, create the folder and add the gems:

   ```bash
   mkdir -p task_server/lib task_server/test task_server/db/migrations
   cd task_server
   bundle init
   bundle add roda puma sequel sqlite3 minitest
   echo "tasks.db*" >> .gitignore
   ```
2. Create `app.rb`:

   ```ruby
   require "roda"
   
   class App < Roda
     route do |r|
       r.root { "Task server is running" }
   
       r.get("hello", String) { |name| "Hello, #{name}" }
     end
   end
   ```
3. Create `config.ru`, the file Puma looks for when it starts:

   ```ruby
   require_relative "app"
   run App.freeze.app
   ```
4. Start it, then try it from a second terminal:

   ```bash
   bundle exec puma -b tcp://127.0.0.1:9292
   ```

   ```bash
   curl http://127.0.0.1:9292/
   curl http://127.0.0.1:9292/hello/Mark
   ```

You should see “Task server is running” and “Hello, Mark”. Puma doesn’t reload files by itself, so from here on press Ctrl+C and start it with `just start-mcp` instead. That uses [watchexec](https://github.com/watchexec/watchexec) to restart Puma whenever you save a Ruby file. Each restart also empties the in-memory test database, so don’t edit server code during an agent test run.

What each piece does:

| Piece | Job |
| --- | --- |
| Puma | Listens on the port and turns HTTP requests into Ruby calls |
| Rack | The agreement between Puma and your app; installed with Roda |
| Roda | Picks which code runs for each path |

Three Roda methods cover this project:

- `r.on "mcp-gem"` matches a path and anything below it.
- `r.is "mcp"` matches that exact path only.
- `r.halt` stops and sends a response right away.

Whatever a matching block returns as a string becomes the response body. The [Roda README](https://github.com/jeremyevans/roda#readme) covers the rest.

## Database and tools

Two tables hold everything: projects, which have names, and tasks, which can belong to a project. A task can also have subtasks. The checks live in the database, so both versions reject bad data the same way.

### Create the tasks table with a migration

The first migration goes in `db/migrations/001_create_tasks.rb`:

```ruby
Sequel.migration do
  change do
    create_table(:tasks) do
      primary_key :id
      String :title, null: false
      String :due_on
      DateTime :completed_at
      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      check Sequel.lit("length(trim(title)) > 0")
      check Sequel.lit("due_on IS date(due_on)")
    end
  end
end
```

The `due_on` check only accepts real dates, so both `friday` and `2027-02-30` fail.

| To do this | Run this |
| --- | --- |
| Apply new migrations | `bundle exec sequel -m db/migrations sqlite://tasks.db` |
| Go back to version 1 | `bundle exec sequel -m db/migrations -M 1 sqlite://tasks.db` |
| Look inside the database | `bundle exec sequel sqlite://tasks.db`, then `DB[:tasks].all` |

Each later change gets the next numbered file. Don’t edit a migration you’ve already run, because Sequel won’t run it twice.

### Add named projects and subtasks

This goes in `db/migrations/002_add_projects.rb`:

```ruby
Sequel.migration do
  up do
    create_table(:projects) do
      primary_key :id
      String :name, null: false, unique: true, collate: :nocase
      DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

      check Sequel.lit("length(trim(name)) > 0")
    end

    alter_table(:tasks) do
      add_foreign_key :project_id, :projects
      add_foreign_key :parent_id, :tasks
    end
  end

  # Plain SQL, because Sequel's drop_column rebuilds the table and loses its checks.
  down do
    run "ALTER TABLE tasks DROP COLUMN parent_id"
    run "ALTER TABLE tasks DROP COLUMN project_id"
    drop_table(:projects)
  end
end
```

- **Names are unique.** “Newsletter” and “newsletter” count as the same project.
- **Projects are optional.** A quick task doesn’t need one.
- **Subtasks follow their parent.** A subtask always lands in its parent’s project.

### Connect to it

`lib/database.rb` opens your real database and refuses to start the app if you forgot a migration. It also builds a second, empty database in memory for testing:

```ruby
require "sequel"
Sequel.extension :migration

MIGRATIONS = File.expand_path("../db/migrations", __dir__)

DB = Sequel.sqlite(ENV.fetch("TASKS_DB", File.expand_path("../tasks.db", __dir__)))
Sequel::Migrator.check_current(DB, MIGRATIONS)

TEST_DB = Sequel.sqlite # in memory, so it's new every time the server starts
Sequel::Migrator.run(TEST_DB, MIGRATIONS)
```

`TaskStore` takes the connection as an argument, so tests can hand it a different one. Its `create` method shows the pattern:

```ruby
def initialize(db)
  @projects = db[:projects]
  @tasks = db[:tasks]
end

def create(title:, due_on: nil, project_id: nil, parent_id: nil)
  project_id = find(parent_id)[:project_id] if parent_id
  find(@tasks.insert(title: title, due_on: due_on, project_id: project_id, parent_id: parent_id))
rescue Sequel::ForeignKeyConstraintViolation
  raise NotFound, "No project with id #{project_id}. Call list_projects to see valid ids."
rescue Sequel::ConstraintViolation
  raise Invalid, "Title can't be blank, and due_on must be a real date like 2027-01-05."
end
```

`insert` returns the new id. `find` is a small private method that returns the task or raises `NotFound`.

Each test gets its own empty database in memory, built from the same migrations:

```ruby
Sequel.extension :migration

def setup
  db = Sequel.sqlite
  Sequel::Migrator.run(db, File.expand_path("../db/migrations", __dir__))
  @store = TaskStore.new(db)
end
```

### The six tools

| Tool | Input | Returns | Hint |
| --- | --- | --- | --- |
| `list_projects` | Nothing | Up to 50 projects with their ids and names | Reads |
| `create_project` | `name` | The new project with its id | Adds |
| `list_tasks` | Optional `status` (open, done or all; default open), `id`, `project_id`, `parent_id` | Up to 50 tasks, soonest due first | Reads |
| `create_task` | `title`, optional `due_on` as YYYY-MM-DD, `project_id`, `parent_id` | The new task with its id | Adds |
| `complete_task` | `id` | The finished task; safe to call twice | Destructive |
| `delete_task` | `id` | The task it deleted, or an error if it still has subtasks | Destructive |

Errors are written for the model, because the model reads them and decides what to try next. An unknown id returns “No task with id 99. Call list\_tasks to see valid ids.” MCP calls this a [tool execution error](https://modelcontextprotocol.io/specification/2025-11-25/server/tools#error-handling), which is separate from a JSON-RPC error. The fields each tool needs are listed under [Tool](https://modelcontextprotocol.io/specification/2025-11-25/server/tools#tool).

The `id` filter on `list_tasks` lets the agent look up one task’s title before it asks you to approve a change. Without it, the 50-task limit could hide the task.

`delete_task` won’t delete a task that has subtasks. Otherwise one approval could wipe out a whole branch you never saw. SQLite enforces this, because `parent_id` is a foreign key, so `TaskStore` only has to turn the error into advice:

```ruby
def delete(id)
  task = find(id)
  @tasks.where(id: id).delete
  task
rescue Sequel::ForeignKeyConstraintViolation
  raise Invalid, "Task #{id} has subtasks. Delete those first."
end
```

It returns the deleted task, so the agent’s log keeps a copy of what was lost.

### Telling clients which tools are destructive

Each tool definition can carry [annotations](https://modelcontextprotocol.io/specification/2025-11-25/schema#toolannotations), which are hints about what the tool does. Add these above `TOOLS`, then give every tool one:

```ruby
READS   = { readOnlyHint: true }.freeze
ADDS    = { readOnlyHint: false, destructiveHint: false }.freeze
CHANGES = { readOnlyHint: false, destructiveHint: true }.freeze

{ name: "complete_task", annotations: CHANGES,
  description: "Mark a task done by id. Safe to call twice.",
  inputSchema: { type: "object", required: ["id"], properties: { id: { type: "integer" } } } },
{ name: "delete_task", annotations: CHANGES,
  description: "Permanently delete one task by id. Can't be undone. A task with subtasks can't be deleted until they are.",
  inputSchema: { type: "object", required: ["id"], properties: { id: { type: "integer" } } } }
```

They go out with `tools/list`, so there’s no new message to handle. `complete_task` counts as destructive because it changes a task that already exists, and there’s no tool to undo it. `delete_task` and `clear_test_data` get `CHANGES` too.

If you leave the hints off, the spec’s default is destructive. The server doesn’t enforce any of this. The [agent](task-agent.md#destructive-tools-and-auto-mode) decides what to do with the hints.

### The test endpoint

The [agent](testing.md#test-mode) has a test mode that creates and deletes a lot of tasks. It gets its own endpoint, so it can never touch your real list.

|  | `/mcp` | `/mcp-test` |
| --- | --- | --- |
| Database | `tasks.db`, your real tasks | In memory, gone when the server stops |
| Tools | The six above | The same six, plus `clear_test_data` |

`clear_test_data` deletes every project and task in the test database, and new ids start at 1 again. Asking `/mcp` for it returns “Unknown tool”, because that endpoint never had it.

The same handler class serves both. A `test` flag adds the extra tool:

```ruby
def initialize(store, test: false)
  @store = store
  @tools = test ? [*TOOLS, CLEAR_TOOL] : TOOLS
end
```

`tools/list` returns `@tools`. `tools/call` checks `@tools` before it runs anything, so hiding the tool also blocks it:

```ruby
raise RpcError.new(-32602, "Unknown tool: #{name}") unless @tools.any? { |tool| tool[:name] == name }
```

In `TaskStore`, set `@db = db` in `initialize`, then add:

```ruby
def clear
  @db.transaction { %i[tasks projects sqlite_sequence].each { |table| @db[table].delete } }
  "Cleared."
end
```

`sqlite_sequence` is where SQLite remembers the last id it used.

## The code

### What goes over the wire

Every message is a [JSON-RPC 2.0](https://www.jsonrpc.org/specification) object sent by [HTTP POST](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#sending-messages-to-the-server). JSON-RPC is a short spec, so read it first: the [request object](https://www.jsonrpc.org/specification#request_object), [notifications](https://www.jsonrpc.org/specification#notification), the [response object](https://www.jsonrpc.org/specification#response_object) and the [examples](https://www.jsonrpc.org/specification#examples) cover what you need. MCP adds [a few rules of its own](https://modelcontextprotocol.io/specification/2025-11-25/basic#messages).

This request creates a task:

```json
{"jsonrpc": "2.0", "id": 3, "method": "tools/call",
 "params": {"name": "create_task", "arguments": {"title": "Learn MCP"}}}
```

The server has to handle these cases:

| Message | Reply | Spec |
| --- | --- | --- |
| `initialize` | Protocol version, capabilities, server name | [Initialization](https://modelcontextprotocol.io/specification/2025-11-25/basic/lifecycle#initialization) |
| `notifications/initialized` | Status 202, empty body | [Sending messages](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#sending-messages-to-the-server) |
| `ping` | An empty result | [Ping](https://modelcontextprotocol.io/specification/2025-11-25/basic/utilities/ping#behavior-requirements) |
| `tools/list` | The six tool definitions | [Listing tools](https://modelcontextprotocol.io/specification/2025-11-25/server/tools#listing-tools) |
| `tools/call` | The tool’s result as text | [Calling tools](https://modelcontextprotocol.io/specification/2025-11-25/server/tools#calling-tools) |
| Any other method | Error -32601, method not found | [JSON-RPC error codes](https://www.jsonrpc.org/specification#error_object) |
| Any request that isn’t a POST | Status 405 | [Listening for messages](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#listening-for-messages-from-the-server) |
| An `MCP-Protocol-Version` header you don’t support | Status 400 | [Protocol version header](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#protocol-version-header) |

These links go to the 2025-11-25 spec on purpose, because that is the version the hand-written server speaks. The site will say a newer version exists.

The newest MCP version (2026-07-28) [replaces `initialize`](https://modelcontextprotocol.io/specification/2026-07-28/changelog#major-changes) with version details on every request. Claude Code tries that first, then [falls back to `initialize`](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http#backward-compatibility) when a server doesn’t support it. The gem handles both.

### Roda app

```ruby
class App < Roda
  SERVERS = {
    "mcp" => McpByHand.new(TaskStore.new(DB)),
    "mcp-test" => McpByHand.new(TaskStore.new(TEST_DB), test: true)
  }.freeze
  LOCAL_HOSTS = %w[127.0.0.1 localhost].freeze

  route do |r|
    # Stops a web page you visit from reaching this server through your browser.
    r.halt [403, {}, []] if env["HTTP_ORIGIN"] || !LOCAL_HOSTS.include?(r.host)

    r.is SERVERS.keys do |path| # matches either path and tells you which one
      r.halt [405, { "allow" => "POST" }, []] unless r.post?

      # No header is fine: the first initialize request doesn't send one.
      version = env["HTTP_MCP_PROTOCOL_VERSION"]
      r.halt [400, {}, []] if version && version != McpByHand::VERSION

      status, body = SERVERS[path].handle(r.body.read)
      response.status = status
      response["content-type"] = "application/json"
      body ? JSON.generate(body) : ""
    end
  end
end
```

`McpByHand::VERSION` is `"2025-11-25"`, and the `initialize` reply uses the same constant. Expect one 400 in the log each time Claude Code connects: it tries the newest version first, gets refused, then sends `initialize`.

### Handler by hand

This is the heart of it: one method that turns a message into a status and a reply. The reply shape is JSON-RPC’s [response object](https://www.jsonrpc.org/specification#response_object), and codes such as -32700 come from its [error object](https://www.jsonrpc.org/specification#error_object).

```ruby
def handle(json)
  message = JSON.parse(json)
  return [202, nil] unless message.key?("id") # a notification: accept it, send no body

  result = dispatch(message["method"], message["params"] || {})
  [200, { jsonrpc: "2.0", id: message["id"], result: result }]
rescue JSON::ParserError
  [400, { jsonrpc: "2.0", id: nil, error: { code: -32700, message: "Parse error" } }]
rescue RpcError => e
  [200, { jsonrpc: "2.0", id: message["id"], error: { code: e.code, message: e.message } }]
end
```

`dispatch` is a `case` statement over the table above.

### The same tool with the gem

```ruby
class CompleteTask < TaskTool # TaskTool turns results and store errors into replies
  tool_name "complete_task"
  description "Mark a task done by id. Safe to call twice."
  input_schema(properties: { id: { type: "integer" } }, required: ["id"])
  annotations(read_only_hint: false, destructive_hint: true)

  def self.call(id:, server_context:)
    reply { server_context[:store].complete(id) }
  end
end
```

It mounts in the Roda app next to the first route:

```ruby
r.on("mcp-gem") { r.run MCP_GEM } # a StreamableHTTPTransport with stateless: true
```

## Running it locally

You start the server yourself and leave it running in a terminal. When you reach the gem version, run `bundle add mcp` first.

1. Start the server:

   ```bash
   bundle exec puma -b tcp://127.0.0.1:9292
   ```
2. Check it without any AI involved:

   ```bash
   curl http://127.0.0.1:9292/mcp -d '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
   ```
3. Connect Claude Code, from the root of this repo:

   ```bash
   claude mcp add --transport http tasks http://127.0.0.1:9292/mcp
   claude mcp list
   ```
4. Ask Claude Code: "Add a task to read the MCP spec, due January 5."

No API key is needed, because Claude Code uses your subscription. Keep the address at `127.0.0.1`, as [MCP’s security rules](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports#security-warning) advise. There is no sign-in, so nothing outside your computer should be able to reach it.

## Build order

Start from the working app in “Set up the project”. Each step ends with something you can run.

1. **Task store.** Write both migrations and run them. Then write `TaskStore` and its [tests](testing.md#task-store-tests) against an in-memory database. No MCP yet.
2. **First reply.** Get the Roda app to answer `initialize`, `ping` and `tools/list`, with a hint on every tool. Answer an unsupported protocol version with a 400. Check each with curl.
3. **Tool calls.** Add `tools/call` for all six tools. Connect Claude Code and manage real tasks with it.
4. **Gem version.** Add the six tool classes and mount them at `/mcp-gem`. Compare the replies from both.
5. **Test endpoint.** Add `/mcp-test` and `clear_test_data`. Check with curl that clearing it leaves your real tasks alone, and that `/mcp` refuses the tool.

Then break it on purpose and watch what Claude does:

- Change a tool’s description to “does task stuff” and see whether Claude still picks it.
- Replace the helpful “no task with id” message with just “error”.
- Send `status: "banana"` to both versions. The gem rejects it before your code runs; by hand, your code has to.
- Stop the server in the middle of a conversation.

**Done when** Claude Code can add, list, complete and delete tasks through both addresses, and you can explain every message in the log.

After this comes [your own agent](task-agent.md): a loop that calls this same server.

## Sources

- [JSON-RPC 2.0 specification](https://www.jsonrpc.org/specification)
- [MCP specification, 2025-11-25](https://modelcontextprotocol.io/specification/2025-11-25) (the hand-written server follows this one)
- [What changed in MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28/changelog)
- [MCP Ruby SDK transports](https://github.com/modelcontextprotocol/ruby-sdk/blob/main/docs/_server/transports.md)
- [Sequel migrations guide](https://sequel.jeremyevans.net/rdoc/files/doc/migration_rdoc.html)
- [Sequel cheat sheet](https://sequel.jeremyevans.net/rdoc/files/doc/cheat_sheet_rdoc.html)
- [Claude Code MCP guide](https://code.claude.com/docs/en/mcp)
