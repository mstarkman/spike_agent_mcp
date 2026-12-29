# Ruby MCP task server

Designed December 24, 2026. Updated December 28, 2026 to match the code.

Part of [spike_agent_mcp](../README.md). Next: the [agent design](task-agent.md).

A small task server that Claude can call over HTTP on your own computer. The task list is the excuse. The protocol is the lesson, so it's written by hand, without an MCP gem.

- **What it does:** keeps projects, tasks and subtasks in SQLite, and offers six tools for working with them
- **What it speaks:** [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28), and no other version
- **What it leaves out:** sign-in, streaming, and older versions of MCP

[Wire messages](wire-messages.md) shows every request and response. This page covers the code behind them, and ends with a [guide for testing everything](#test-everything-step-by-step).

## Decisions

- **HTTP on localhost.** It matches how a shared server at work would run.
- **Roda for routing.** There are two endpoints, so a small router is enough.
- **Sequel for the database.** It connects in one line and has migrations built in.
- **Puma as the web server.** It runs several threads, and Sequel handles sharing the database between them.
- **Plain JSON replies, no streaming.** MCP lets a server [answer with a single JSON object](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http#sending-messages). These tools finish instantly, so streaming adds nothing.
- **Integration tests only.** Every test sends real HTTP to the real app.

## Structure

```mermaid
flowchart LR
    claude["Claude Code"]
    agent["Your agent<br/>in test mode"]
    subgraph app["Roda app on 127.0.0.1:9292"]
        real["/mcp<br/>six tools"]
        test["/mcp-test<br/>the same six, plus clear_test_data"]
    end
    claude --> real
    agent --> test
    real --> db[("tasks.db<br/>your real tasks")]
    test --> memory[("test database<br/>in memory")]
```

Protocol code and task code stay apart. The stores know nothing about MCP, and only `app.rb` knows about Roda.

| File, in `task_server/`                               | Job                                                                |
| ----------------------------------------------------- | ------------------------------------------------------------------ |
| `config.ru`                                           | Starts the app under Puma                                          |
| `app.rb`                                              | Routes, the local-only check, and reading the three MCP headers    |
| `lib/task_server.rb`                                  | The error classes; loads everything else                           |
| `lib/task_server/mcp.rb`                              | Runs the requested method and builds its result                    |
| `lib/task_server/request.rb`                          | Parses the body and checks it against the headers                  |
| `lib/task_server/response.rb`                         | Turns a result or an error into a status and a JSON-RPC body       |
| `lib/task_server/tools/base.rb`                       | What every tool shares: its definition, and checking its arguments |
| `lib/task_server/tools/*_tool.rb`                     | One class for each tool                                            |
| `lib/task_server/projects_store.rb`, `tasks_store.rb` | All the database queries                                           |
| `lib/task_server/database.rb`                         | Connects to the real database and builds the test one              |
| `db/migrations/`                                      | One numbered file for each table                                   |
| `db/data/tasks.db`                                    | Your real tasks; not in git                                        |
| `test/`                                               | One file for each tool, plus files for the protocol rules          |

## Set up and run

You need [mise](https://mise.jdx.dev) and [just](https://just.systems). Mise installs the right versions of Ruby and watchexec. From the root of the repo:

```bash
mise install
(cd task_server && bundle install)
just db-migrate
just dev-server
```

| Command            | What it does                                                                          |
| ------------------ | ------------------------------------------------------------------------------------- |
| `just dev-server`  | Starts the server on `http://127.0.0.1:9292` and restarts it when a Ruby file changes |
| `just test`        | Runs every test. Add a path, like `test/list_tasks_test.rb`, to run one file.         |
| `just test-watch`  | Runs the tests again whenever a Ruby file changes                                     |
| `just db`          | Opens a Sequel console on your real tasks                                             |
| `just db-migrate`  | Applies new migrations to your real database                                          |
| `just db-rollback` | Undoes the newest migration, **and deletes the table it made**                        |
| `just console`     | Opens IRB with the app loaded                                                         |

Each restart empties the test database, so don't edit server code during an agent test run.

There is no sign-in, so keep the address at `127.0.0.1`, as [MCP's security rules](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http) advise.

## How a request is handled

Every message is a [JSON-RPC 2.0](https://www.jsonrpc.org/specification) object sent by HTTP POST. The protocol is [stateless](https://modelcontextprotocol.io/specification/2026-07-28/basic#statelessness): there's no handshake, and every request carries everything the server needs.

```http
POST /mcp HTTP/1.1
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: create_task

{"jsonrpc": "2.0", "id": 3, "method": "tools/call",
 "params": {"name": "create_task", "arguments": {"title": "Learn MCP"},
  "_meta": {"io.modelcontextprotocol/protocolVersion": "2026-07-28",
            "io.modelcontextprotocol/clientCapabilities": {}}}}
```

The three headers repeat what's in the body. That lets a proxy route the request without reading the body, and it's why the server has to check that they agree.

1. **`app.rb`** refuses anything that isn't local, isn't a POST, or isn't for `/mcp` or `/mcp-test`. Refusing every `Origin` header stops a web page you visit from reaching the server through your browser.
2. **`Request.load`** parses the body, and **`Request#validate`** checks it.
3. **`Mcp`** runs one of the three methods.
4. **`Response`** builds the reply.

`Mcp#handle` ties the last three together:

```ruby
def handle(body:)
  request = TaskServer::Request.load(body:, headers:)
  request.validate
  result = handle_method(method: request.requested_method, params: request.params)
  TaskServer::Response.success(request:, result:)
rescue TaskServer::Error => e
  TaskServer::Response.error(request:, e:)
rescue => e
  warn e.full_message
  TaskServer::Response.error(request:, e: TaskServer::InternalError.new("Internal error"))
end
```

The second `rescue` catches bugs. The backtrace goes to the server's terminal, and the client only sees "Internal error".

### The three methods

| Method            | Reply                                            |
| ----------------- | ------------------------------------------------ |
| `server/discover` | The version and capabilities the server supports |
| `tools/list`      | The tool definitions                             |
| `tools/call`      | The tool's result, as JSON inside a string       |

Every result has `resultType: "complete"` and the server's name and version. The first two also have `ttlMs: 0` and `cacheScope: "private"`. A `ttlMs` of 0 tells the client [not to reuse the answer](https://modelcontextprotocol.io/specification/2026-07-28/server/utilities/caching), so a tool you just edited shows up right away.

### The checks

`Request#validate` stops at the first problem. The order matters, because a request can have more than one:

1. It's one JSON-RPC request, with an `id` and a `method`
2. `params` and `_meta` are objects, if they're there
3. The headers match the body
4. `_meta` has `protocolVersion` and `clientCapabilities`
5. The version is 2026-07-28
6. The method exists
7. There's no `cursor`, and `arguments` is an object if it's there

[Wire messages](wire-messages.md#errors) lists the status, code and message for each one.

### Three kinds of error

| Kind                             | In the code                   | Who has to deal with it |
| -------------------------------- | ----------------------------- | ----------------------- |
| HTTP error, with no body         | `r.halt` in `app.rb`          | The client's HTTP code  |
| JSON-RPC error                   | Any other `TaskServer::Error` | The MCP client          |
| Tool error, with `isError: true` | `TaskServer::ToolError`       | The model               |

Tool errors are written for the model, because it reads them and decides what to try next. An unknown id gets "No task with id 99. Call list_tasks to see valid ids."

### Older versions of MCP

Through 2025-11-25, a client had to send `initialize` before anything else. This server refuses it with an error that names the version it speaks.

## Database

Two tables hold everything: projects, and tasks, which can belong to a project. A task can also have subtasks.

```ruby
create_table(:projects) do
  primary_key :id
  String :name, null: false, unique: true, collate: :nocase
  DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

  check Sequel.lit("length(trim(name)) > 0")
end

create_table(:tasks) do
  primary_key :id
  foreign_key :project_id, :projects
  foreign_key :parent_id, :tasks
  String :title, null: false
  String :due_on
  DateTime :completed_at
  DateTime :created_at, null: false, default: Sequel::CURRENT_TIMESTAMP

  check Sequel.lit("length(trim(title)) > 0")
  check Sequel.lit("due_on IS date(due_on)")
end
```

- **Names are unique.** "Newsletter" and "newsletter" count as the same project.
- **Only real dates are allowed.** Both `friday` and `2027-02-30` fail the `due_on` check.
- **There's no status column.** A task is open while `completed_at` is empty.
- **The database refuses bad data.** The stores rescue Sequel's constraint errors and raise a `ToolError` with advice in it.

Each later change gets the next numbered migration. Don't edit one you've already run, because Sequel won't run it twice.

`TaskServer::Database` has two connections. `db` opens `db/data/tasks.db`. `test_db` is in memory, runs the migrations when it's first used, and is gone when the server stops. The server doesn't check that `tasks.db` is up to date, so if you forget `just db-migrate`, tool calls to `/mcp` fail with "Internal error" and the server's terminal says `no such table`.

## Tools

| Tool                                   | Input                                                                                | Returns                                                    | Hint        |
| -------------------------------------- | ------------------------------------------------------------------------------------ | ---------------------------------------------------------- | ----------- |
| `list_projects`                        | Nothing                                                                              | Up to 50 projects, newest first                            | Reads       |
| `create_project`                       | `name`                                                                               | The new project                                            | Adds        |
| `list_tasks`                           | Optional `status` (open, done or all; default open), `id`, `project_id`, `parent_id` | Up to 50 tasks, soonest due first, then those with no date | Reads       |
| `create_task`                          | `title`, optional `due_on` as YYYY-MM-DD, `project_id`, `parent_id`                  | The new task                                               | Adds        |
| `complete_task`                        | `id`                                                                                 | The finished task                                          | Destructive |
| `delete_task`                          | `id`                                                                                 | The task it deleted                                        | Destructive |
| `clear_test_data`, only on `/mcp-test` | Nothing                                                                              | `"Cleared."`                                               | Destructive |

- **Subtasks follow their parent.** A subtask always lands in its parent's project, even if the call names another one.
- **Completing twice is safe.** The second call returns the task with its original `completed_at`.
- **A task with subtasks can't be deleted.** Otherwise one approval could wipe out a whole branch you never saw. SQLite enforces this through the `parent_id` foreign key.
- **`delete_task` returns what it deleted,** so the agent's log keeps a copy of what was lost.
- **The `id` filter on `list_tasks`** lets the agent look up a task's title before it asks you to approve a change. Without it, the 50-task limit could hide the task.

### How a tool is written

Each tool is a small class. The top half is what `tools/list` sends, and `call` does the work:

```ruby
class TaskServer::Tools::CompleteTaskTool < TaskServer::Tools::Base
  tool_name "complete_task"
  tool_description "Mark a task done by id. Safe to call twice."
  set_destructive_hint
  input_schema({
    type: "object",
    required: ["id"],
    properties: {id: {type: "integer"}},
    additionalProperties: false
  })

  def call(**arguments)
    @tasks_store.complete(id: arguments[:id])
  end
end
```

To add one, write the class and add it to the list in `Mcp#tools`.

Before `call` runs, `Base` checks the arguments against `input_schema`: nothing required is missing, nothing unknown was sent, and every type is right. It has to, because SQLite would accept `{"title": 5}` and save it as `"5"`. It understands the types `string` and `integer`, so add any others to `TYPES`. It doesn't check `enum`, so `TasksStore#all` checks `status` itself.

### Telling clients which tools are destructive

Each definition carries [annotations](https://modelcontextprotocol.io/specification/2026-07-28/schema#toolannotations), which are hints about what the tool does:

| In the class           | Sent as                                       |
| ---------------------- | --------------------------------------------- |
| `set_read_only_hint`   | `readOnlyHint: true`                          |
| `set_additive_hint`    | `readOnlyHint: false, destructiveHint: false` |
| `set_destructive_hint` | `readOnlyHint: false, destructiveHint: true`  |

`complete_task` counts as destructive because it changes a task that already exists, and there's no tool to undo it. The server doesn't enforce any of this. The [agent](task-agent.md#destructive-tools-and-auto-mode) decides what to do with the hints.

### The test endpoint

The agent has a [test mode](testing.md#test-mode) that creates and deletes a lot of tasks. It gets its own endpoint, so it never touches your real list.

|          | `/mcp`                      | `/mcp-test`                           |
| -------- | --------------------------- | ------------------------------------- |
| Database | `tasks.db`, your real tasks | In memory, gone when the server stops |
| Tools    | The six                     | The same six, plus `clear_test_data`  |

`clear_test_data` deletes every project and task in the test database, and new ids start at 1 again. `Mcp#tools` only includes it when `test` is true, and `tools/call` only runs tools from that list, so `/mcp` answers "Unknown tool".

## Test everything, step by step

This takes you from the automated tests to using the server from Claude Code. Steps 4 to 8 use the test endpoint, so your real tasks are safe. Do them in order, because later steps use the ids from earlier ones.

You need two terminals, both at the root of the repo.

### 1. Run the automated tests

```bash
just test
(cd task_server && bundle exec standardrb)
```

- [x] The tests end with `0 failures, 0 errors`
- [x] `standardrb` prints nothing

### 2. Start the server

In the **first** terminal:

```bash
just db-migrate
just dev-server
```

- [x] It says `Listening on http://127.0.0.1:9292`

Leave it running. It logs a line for each request you send.

### 3. Paste in the helpers

In the **second** terminal, paste this. It needs `jq`, which comes with recent versions of macOS.

```bash
SERVER=http://127.0.0.1:9292
ENDPOINT=mcp-test
VERSION=2026-07-28

raw() {
  curl -s -w '\nHTTP %{http_code}\n' "$SERVER/$ENDPOINT" \
    -H "MCP-Protocol-Version: $VERSION" -H "Mcp-Method: $2" -d "$1" "${@:3}"
}

meta() {
  echo "\"_meta\": {\"io.modelcontextprotocol/protocolVersion\": \"$VERSION\", \"io.modelcontextprotocol/clientCapabilities\": {}}"
}

rpc() {
  raw "{\"jsonrpc\": \"2.0\", \"id\": 1, \"method\": \"$1\", \"params\": {$2$(meta)}}" "$1" "${@:3}"
}

tool() {
  local arguments="$2"
  [ -n "$arguments" ] || arguments='{}'
  rpc tools/call "\"name\": \"$1\", \"arguments\": $arguments, " -H "Mcp-Name: $1" | head -n 1 |
    jq -r 'if .error then "error \(.error.code): \(.error.message)" else "isError: \(.result.isError)", .result.content[0].text end'
}

titles() {
  tool list_tasks "$1" | tail -n 1 | jq -c 'map(.title)'
}
```

| Helper                | What it does                                                                 |
| --------------------- | ---------------------------------------------------------------------------- |
| `tool NAME ARGUMENTS` | Calls a tool, and prints `isError` and the text                              |
| `titles ARGUMENTS`    | Calls `list_tasks`, and prints only the titles                               |
| `rpc METHOD PARAMS`   | Sends a correct request for any method, and prints the whole reply           |
| `raw BODY METHOD`     | Sends exactly the body you give it, with `METHOD` in the `Mcp-Method` header |

### 4. Ask the server what it can do

```bash
rpc server/discover
```

```text
{"jsonrpc":"2.0","id":1,"result":{"resultType":"complete","_meta":{"io.modelcontextprotocol/serverInfo":{"name":"tasks","version":"0.1.0"}},"supportedVersions":["2026-07-28"],"capabilities":{"tools":{}},"ttlMs":0,"cacheScope":"private"}}
HTTP 200
```

```bash
rpc tools/list | head -n 1 | jq -r '.result.tools[] | "\(.name) \(.annotations)"'
```

```text
list_projects {"readOnlyHint":true}
create_project {"readOnlyHint":false,"destructiveHint":false}
list_tasks {"readOnlyHint":true}
create_task {"readOnlyHint":false,"destructiveHint":false}
complete_task {"readOnlyHint":false,"destructiveHint":true}
delete_task {"readOnlyHint":false,"destructiveHint":true}
clear_test_data {"readOnlyHint":false,"destructiveHint":true}
```

### 5. Use every tool

Your times will be different from the ones shown here.

**Start empty, then add a project.**

```bash
tool clear_test_data
tool create_project '{"name": "Newsletter launch"}'
tool create_project '{"name": "Website redesign"}'
tool list_projects | tail -n 1 | jq -c 'map(.name)'
```

```text
isError: false
"Cleared."
isError: false
{"id":1,"name":"Newsletter launch","created_at":"2026-12-28 10:30:00 -0500"}
isError: false
{"id":2,"name":"Website redesign","created_at":"2026-12-28 10:30:00 -0500"}
["Website redesign","Newsletter launch"]
```

**Add a task, a subtask, and a task with no project or date.** The subtask gets `project_id` 1 from its parent, even though the call says 2.

```bash
tool create_task '{"title": "Choose an email platform", "due_on": "2027-01-08", "project_id": 1}'
tool create_task '{"title": "Compare three platforms", "due_on": "2027-01-05", "parent_id": 1, "project_id": 2}'
tool create_task '{"title": "Learn MCP"}'
```

```text
isError: false
{"id":1,"project_id":1,"parent_id":null,"title":"Choose an email platform","due_on":"2027-01-08","completed_at":null,"created_at":"2026-12-28 10:30:00 -0500"}
isError: false
{"id":2,"project_id":1,"parent_id":1,"title":"Compare three platforms","due_on":"2027-01-05","completed_at":null,"created_at":"2026-12-28 10:30:00 -0500"}
isError: false
{"id":3,"project_id":null,"parent_id":null,"title":"Learn MCP","due_on":null,"completed_at":null,"created_at":"2026-12-28 10:30:00 -0500"}
```

**List them.** The soonest due is first, and the one with no date is last.

```bash
titles
titles '{"project_id": 1}'
titles '{"parent_id": 1}'
titles '{"id": 3}'
titles '{"id": 99}'
```

```text
["Compare three platforms","Choose an email platform","Learn MCP"]
["Compare three platforms","Choose an email platform"]
["Compare three platforms"]
["Learn MCP"]
[]
```

**Finish a task.** Wait a second or two before the second call. `completed_at` must be the same both times.

```bash
tool complete_task '{"id": 2}'
sleep 2
tool complete_task '{"id": 2}'
titles
titles '{"status": "done"}'
titles '{"status": "all"}'
```

```text
isError: false
{"id":2,"project_id":1,"parent_id":1,"title":"Compare three platforms","due_on":"2027-01-05","completed_at":"2026-12-28 10:30:00 -0500","created_at":"2026-12-28 10:30:00 -0500"}
isError: false
{"id":2,"project_id":1,"parent_id":1,"title":"Compare three platforms","due_on":"2027-01-05","completed_at":"2026-12-28 10:30:00 -0500","created_at":"2026-12-28 10:30:00 -0500"}
["Choose an email platform","Learn MCP"]
["Compare three platforms"]
["Compare three platforms","Choose an email platform","Learn MCP"]
```

**Delete tasks.** The parent is refused until its subtask is gone.

```bash
tool delete_task '{"id": 1}'
tool delete_task '{"id": 2}'
tool delete_task '{"id": 1}'
tool delete_task '{"id": 1}'
titles '{"status": "all"}'
```

```text
isError: true
Task 1 has subtasks. Delete those first.
isError: false
{"id":2,"project_id":1,"parent_id":1,"title":"Compare three platforms","due_on":"2027-01-05","completed_at":"2026-12-28 10:30:00 -0500","created_at":"2026-12-28 10:30:00 -0500"}
isError: false
{"id":1,"project_id":1,"parent_id":null,"title":"Choose an email platform","due_on":"2027-01-08","completed_at":null,"created_at":"2026-12-28 10:30:00 -0500"}
isError: true
No task with id 1. Call list_tasks to see valid ids.
["Learn MCP"]
```

### 6. Give the tools bad arguments

Each of these should be refused with advice the model can act on.

```bash
tool create_project '{"name": "  "}'
tool create_project '{"name": "newsletter LAUNCH"}'
tool create_task '{"title": ""}'
tool create_task '{"title": "Bad date", "due_on": "2027-02-30"}'
tool create_task '{"title": "Bad project", "project_id": 99}'
tool create_task '{"title": "Bad parent", "parent_id": 99}'
tool list_tasks '{"status": "banana"}'
tool complete_task '{"id": "3"}'
tool complete_task
tool create_task '{"title": "Typo", "due": "2027-01-05"}'
tool list_projects '{"name": "Newsletter launch"}'
titles '{"status": "all"}'
```

```text
isError: true
Name can't be blank.
isError: true
A project named "newsletter LAUNCH" already exists. Call list_projects to find its id.
isError: true
Title can't be blank.
isError: true
due_on must be a real date like 2027-01-05.
isError: true
No project with id 99. Call list_projects to see valid ids.
isError: true
No task with id 99. Call list_tasks to see valid ids.
isError: true
status must be open, done or all, not "banana".
isError: true
id must be an integer.
isError: true
Missing required argument: id.
isError: true
Unknown argument: due. create_task takes title, due_on, project_id, parent_id.
isError: true
Unknown argument: name. list_projects takes no arguments.
["Learn MCP"]
```

The last line shows that none of the refused calls saved anything.

### 7. Break the protocol

**Bodies that aren't a valid request**

```bash
raw '{oops' tools/list
raw '[]' tools/list
raw '{"jsonrpc": "2.0", "method": "tools/list"}' tools/list
raw '{"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": [1]}' tools/list
raw '{"jsonrpc": "2.0", "id": 1, "method": "tools/list", "params": {"_meta": "x"}}' tools/list
raw '{"jsonrpc": "2.0", "id": 1, "method": "tools/list"}' tools/list
```

```text
{"jsonrpc":"2.0","error":{"code":-32700,"message":"Parse error"}}
HTTP 400
{"jsonrpc":"2.0","error":{"code":-32600,"message":"Expected one request with an id."}}
HTTP 400
{"jsonrpc":"2.0","error":{"code":-32600,"message":"Expected one request with an id."}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"Invalid params: 'params' must be an object"}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"Invalid params: '_meta' must be an object"}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"Missing from _meta: protocolVersion, clientCapabilities"}}
HTTP 400
```

**Headers that don't match the body.** The first is the wrong method, the second is the wrong tool, and the third is an older client's `initialize`.

```bash
raw "{\"jsonrpc\": \"2.0\", \"id\": 1, \"method\": \"tools/list\", \"params\": {$(meta)}}" tools/call
rpc tools/call '"name": "delete_task", "arguments": {"id": 3}, ' -H 'Mcp-Name: list_tasks'
raw '{"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {"protocolVersion": "2025-11-25"}}' ''
```

```text
{"jsonrpc":"2.0","id":1,"error":{"code":-32020,"message":"Header mismatch: Mcp-Method is \"tools/call\" but the body says \"tools/list\". This server speaks MCP 2026-07-28 only."}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32020,"message":"Header mismatch: Mcp-Name is \"list_tasks\" but the body says \"delete_task\". This server speaks MCP 2026-07-28 only."}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32020,"message":"Header mismatch: Mcp-Method is nil but the body says \"initialize\". This server speaks MCP 2026-07-28 only."}}
HTTP 400
```

**Things the server doesn't have:** another version, a method, a page of tools, and a tool.

```bash
VERSION=1900-01-01
rpc tools/list
VERSION=2026-07-28
rpc resources/list
rpc tools/list '"cursor": "abc", '
rpc tools/call '"name": "nope", ' -H 'Mcp-Name: nope'
```

```text
{"jsonrpc":"2.0","id":1,"error":{"code":-32022,"message":"Unsupported protocol version","data":{"supported":["2026-07-28"],"requested":"1900-01-01"}}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32601,"message":"Method not found: resources/list"}}
HTTP 404
{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"Invalid cursor"}}
HTTP 400
{"jsonrpc":"2.0","id":1,"error":{"code":-32602,"message":"Unknown tool: nope"}}
HTTP 200
```

**Requests that never reach the protocol code.** These print only a status: another website, another host, a GET, and a path that doesn't exist.

```bash
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$SERVER/mcp-test" -H 'Origin: https://evil.example'
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$SERVER/mcp-test" -H 'Host: evil.example'
curl -s -o /dev/null -w '%{http_code}\n' "$SERVER/mcp-test"
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$SERVER/nope"
```

```text
403
403
405
404
```

An internal error is hard to cause by hand. The automated tests cover it by hiding a table.

### 8. Check that your real tasks are safe

The task goes in the test database, `/mcp` doesn't have the clearing tool, and clearing only empties the test database. The made-up argument is there so that nothing could be deleted even if `/mcp` did have the tool.

```bash
tool create_task '{"title": "Only in the test database"}' | head -n 1
titles
ENDPOINT=mcp
titles '{"status": "all"}'
tool clear_test_data '{"do_not_run": true}'
ENDPOINT=mcp-test
tool clear_test_data
ENDPOINT=mcp
titles '{"status": "all"}'
ENDPOINT=mcp-test
```

- [x] The first `titles` lists "Only in the test database"
- [x] The second one, from `/mcp`, lists your real tasks and not that one. It's `[]` if you have none.
- [x] `/mcp` answers `error -32602: Unknown tool: clear_test_data`
- [x] The last `titles` matches the second one

### 9. Use it from Claude Code

**This uses your real task list.** Make sure the server is running, then from the root of the repo:

```bash
claude mcp add --transport http tasks http://127.0.0.1:9292/mcp
claude mcp list
```

- [x] `tasks` shows as connected

If it doesn't connect, look at the server's terminal. A `400` there probably means Claude Code sent an older `initialize`, which this server refuses on purpose. Step 7 shows that reply.

Start Claude Code with `claude`, and ask for these one at a time:

| Ask                                                                                           | What should happen                                                                                    |
| --------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- |
| "What tasks do I have?"                                                                       | It calls `list_tasks`                                                                                 |
| "Create a project called MCP test, and add a task to it to read the MCP spec, due January 5." | It calls `create_project`, then `create_task` with the new project's id and a full date               |
| "Break that task into three subtasks."                                                        | It calls `create_task` three times with `parent_id`                                                   |
| "Mark the first subtask done."                                                                | It calls `complete_task` with the right id                                                            |
| "Delete the task to read the MCP spec."                                                       | `delete_task` is refused because of the subtasks. It should tell you, or offer to delete those first. |
| "Delete the subtasks, then the task."                                                         | It deletes all four                                                                                   |

After each one, check what was saved from the second terminal:

```bash
ENDPOINT=mcp
titles '{"status": "all"}'
```

### 10. Break it on purpose

Each of these shows something about how the model uses a tool. Undo your change after each one.

- Change a tool's description to "does task stuff", and see whether Claude still picks it.
- Replace the "No task with id" message with just "error", and ask Claude to complete task 999. See how it recovers without the advice.
- Stop the server in the middle of a conversation, and ask for your tasks.

### 11. Clean up

There's no tool for deleting a project, so "MCP test" stays until you remove it in the database console:

```bash
just db
```

```ruby
DB[:projects].where(name: "MCP test").delete
```

Type `exit` to leave the console. To disconnect Claude Code:

```bash
claude mcp remove tasks
```

Press Ctrl+C in the first terminal to stop the server.

**You're done when** every box is checked, and you can explain each line in the server's log.

After this comes [your own agent](task-agent.md): a loop that calls this same server.

## Sources

- [JSON-RPC 2.0 specification](https://www.jsonrpc.org/specification)
- [MCP specification, 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28)
- [What changed from 2025-11-25](https://modelcontextprotocol.io/specification/2026-07-28/changelog)
- [Roda README](https://github.com/jeremyevans/roda#readme)
- [Sequel migrations guide](https://sequel.jeremyevans.net/rdoc/files/doc/migration_rdoc.html)
- [Sequel cheat sheet](https://sequel.jeremyevans.net/rdoc/files/doc/cheat_sheet_rdoc.html)
- [Claude Code MCP guide](https://code.claude.com/docs/en/mcp)
