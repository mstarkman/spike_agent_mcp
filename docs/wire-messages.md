# Wire messages: every request and response

Part of [spike_agent_mcp](../README.md). The [task server](task-server.md) page explains the code and why it works this way. This page only shows what goes over the wire.

It covers the hand-written server at `/mcp` and `/mcp-test`, speaking [MCP 2026-07-28](https://modelcontextprotocol.io/specification/2026-07-28). It handles three methods. Everything else is an error.

- **[Calls that work](#calls-that-work):** [`server/discover`](#serverdiscover), [`tools/list`](#toolslist), and [`tools/call`](#toolscall) for each tool
- **[Errors](#errors):** [no JSON-RPC body](#http-errors-with-no-body), [JSON-RPC errors](#json-rpc-errors), and [tool errors](#tool-errors)
- **[Choices](#choices):** what this server does where the spec gives no answer

## What every message has in common

**Requests**

| Part | Rule |
| --- | --- |
| `MCP-Protocol-Version` | Always sent. Must equal `_meta["io.modelcontextprotocol/protocolVersion"]`. |
| `Mcp-Method` | Always sent. Must equal the body's `method`. |
| `Mcp-Name` | Sent for `tools/call`. Must equal `params.name`. It can arrive encoded, so decode it before comparing: `=?base64?bGlzdF9wcm9qZWN0cw==?=` is `list_projects`. Leave it out for the other methods. |
| `id` | A string or an integer, never `null`. Send back the same value and type. |
| `_meta` | `protocolVersion` and `clientCapabilities` are required. `clientInfo` is optional. |
| `Accept`, `Content-Type` | Clients must send this `Accept`. The spec gives no error for a wrong value of either, so this server doesn't check them. |

**Responses**

- A reply has either `result` or `error`, never both.
- Every `result` has `resultType: "complete"`. `serverInfo` in `_meta` is recommended, and this server always sends it.
- The examples leave out `Date` and `Content-Length`, which Puma adds. Bodies are spread over several lines here so you can read them. The real ones are on one line, and `_meta` comes before the other fields in `result`. The order of keys means nothing in JSON.

## Calls that work

### server/discover

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: server/discover

{
  "jsonrpc": "2.0",
  "id": "discover-1",
  "method": "server/discover",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": "discover-1",
  "result": {
    "resultType": "complete",
    "supportedVersions": ["2026-07-28"],
    "capabilities": {"tools": {}},
    "ttlMs": 0,
    "cacheScope": "private",
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

### tools/list

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/list

{
  "jsonrpc": "2.0",
  "id": 1,
  "method": "tools/list",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "resultType": "complete",
    "tools": [
      {
        "name": "list_projects",
        "description": "List up to 50 projects with their ids and names.",
        "annotations": {"readOnlyHint": true},
        "inputSchema": {"type": "object", "additionalProperties": false}
      },
      {
        "name": "create_project",
        "description": "Create a project. Names are unique, ignoring case.",
        "annotations": {"readOnlyHint": false, "destructiveHint": false},
        "inputSchema": {
          "type": "object",
          "required": ["name"],
          "properties": {"name": {"type": "string"}},
          "additionalProperties": false
        }
      },
      {
        "name": "list_tasks",
        "description": "List up to 50 tasks, soonest due first. Shows open tasks unless you pass status.",
        "annotations": {"readOnlyHint": true},
        "inputSchema": {
          "type": "object",
          "properties": {
            "status": {"type": "string", "enum": ["open", "done", "all"], "default": "open"},
            "id": {"type": "integer"},
            "project_id": {"type": "integer"},
            "parent_id": {"type": "integer"}
          },
          "additionalProperties": false
        }
      },
      {
        "name": "create_task",
        "description": "Create a task. Pass parent_id to make it a subtask, which puts it in its parent's project.",
        "annotations": {"readOnlyHint": false, "destructiveHint": false},
        "inputSchema": {
          "type": "object",
          "required": ["title"],
          "properties": {
            "title": {"type": "string"},
            "due_on": {"type": "string", "description": "YYYY-MM-DD"},
            "project_id": {"type": "integer"},
            "parent_id": {"type": "integer"}
          },
          "additionalProperties": false
        }
      },
      {
        "name": "complete_task",
        "description": "Mark a task done by id. Safe to call twice.",
        "annotations": {"readOnlyHint": false, "destructiveHint": true},
        "inputSchema": {
          "type": "object",
          "required": ["id"],
          "properties": {"id": {"type": "integer"}},
          "additionalProperties": false
        }
      },
      {
        "name": "delete_task",
        "description": "Permanently delete one task by id. Can't be undone. A task with subtasks can't be deleted until they are.",
        "annotations": {"readOnlyHint": false, "destructiveHint": true},
        "inputSchema": {
          "type": "object",
          "required": ["id"],
          "properties": {"id": {"type": "integer"}},
          "additionalProperties": false
        }
      }
    ],
    "ttlMs": 0,
    "cacheScope": "private",
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

There is no `nextCursor`, because all the tools fit in one reply.

`/mcp-test` returns the same list with one more tool at the end:

```json
{
  "name": "clear_test_data",
  "description": "Delete every project and task in the test database.",
  "annotations": {"readOnlyHint": false, "destructiveHint": true},
  "inputSchema": {"type": "object", "additionalProperties": false}
}
```

### tools/call

The tool's data goes in `content[0].text` as a string of JSON, so it gets encoded twice. That's where the `\"` comes from.

#### create_project

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: create_project

{
  "jsonrpc": "2.0",
  "id": 2,
  "method": "tools/call",
  "params": {
    "name": "create_project",
    "arguments": {"name": "Newsletter launch"},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 2,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "{\"id\":1,\"name\":\"Newsletter launch\",\"created_at\":\"2026-12-25 08:38:48 -0500\"}"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

#### list_projects

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: list_projects

{
  "jsonrpc": "2.0",
  "id": 3,
  "method": "tools/call",
  "params": {
    "name": "list_projects",
    "arguments": {},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 3,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "[{\"id\":1,\"name\":\"Newsletter launch\",\"created_at\":\"2026-12-25 08:38:48 -0500\"}]"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

Projects come back newest first, 50 at most. `arguments` is optional, and a missing one counts as `{}`. With no projects, `text` is `"[]"`.

#### create_task

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: create_task

{
  "jsonrpc": "2.0",
  "id": 4,
  "method": "tools/call",
  "params": {
    "name": "create_task",
    "arguments": {
      "title": "Choose an email platform",
      "due_on": "2027-01-08",
      "project_id": 1
    },
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 4,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "{\"id\":1,\"project_id\":1,\"parent_id\":null,\"title\":\"Choose an email platform\",\"due_on\":\"2027-01-08\",\"completed_at\":null,\"created_at\":\"2026-12-25 08:38:48 -0500\"}"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

Only `title` is required. A subtask sends `parent_id`, and its `project_id` comes from the parent, even if the request sends a different one:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: create_task

{
  "jsonrpc": "2.0",
  "id": 5,
  "method": "tools/call",
  "params": {
    "name": "create_task",
    "arguments": {
      "title": "Compare three platforms",
      "due_on": "2027-01-05",
      "parent_id": 1
    },
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 5,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "{\"id\":2,\"project_id\":1,\"parent_id\":1,\"title\":\"Compare three platforms\",\"due_on\":\"2027-01-05\",\"completed_at\":null,\"created_at\":\"2026-12-25 08:38:48 -0500\"}"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

#### list_tasks

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: list_tasks

{
  "jsonrpc": "2.0",
  "id": 6,
  "method": "tools/call",
  "params": {
    "name": "list_tasks",
    "arguments": {"project_id": 1},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 6,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "[{\"id\":2,\"project_id\":1,\"parent_id\":1,\"title\":\"Compare three platforms\",\"due_on\":\"2027-01-05\",\"completed_at\":null,\"created_at\":\"2026-12-25 08:38:48 -0500\"},{\"id\":1,\"project_id\":1,\"parent_id\":null,\"title\":\"Choose an email platform\",\"due_on\":\"2027-01-08\",\"completed_at\":null,\"created_at\":\"2026-12-25 08:38:48 -0500\"}]"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

| `arguments` | Returns |
| --- | --- |
| `{}` | Open tasks |
| `{"status": "done"}` | Finished tasks |
| `{"status": "all"}` | Both |
| `{"id": 1, "status": "all"}` | A list with that one task, open or done |
| `{"parent_id": 1}` | Open subtasks of task 1 |
| `{"id": 99}` | `[]`. A filter that matches nothing isn't an error. |

Filters can be combined. Tasks come back soonest due first, 50 at most. Tasks with no due date go last, and tasks due the same day are in the order they were created.

#### complete_task

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: complete_task

{
  "jsonrpc": "2.0",
  "id": 7,
  "method": "tools/call",
  "params": {
    "name": "complete_task",
    "arguments": {"id": 2},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 7,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "{\"id\":2,\"project_id\":1,\"parent_id\":1,\"title\":\"Compare three platforms\",\"due_on\":\"2027-01-05\",\"completed_at\":\"2026-12-25 09:12:03 -0500\",\"created_at\":\"2026-12-25 08:38:48 -0500\"}"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

Calling it again gives the same reply, with the original `completed_at`. It isn't an error.

#### delete_task

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: delete_task

{
  "jsonrpc": "2.0",
  "id": 8,
  "method": "tools/call",
  "params": {
    "name": "delete_task",
    "arguments": {"id": 2},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 8,
  "result": {
    "resultType": "complete",
    "content": [
      {
        "type": "text",
        "text": "{\"id\":2,\"project_id\":1,\"parent_id\":1,\"title\":\"Compare three platforms\",\"due_on\":\"2027-01-05\",\"completed_at\":\"2026-12-25 09:12:03 -0500\",\"created_at\":\"2026-12-25 08:38:48 -0500\"}"
      }
    ],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

The reply is the task as it was before it was deleted. A second call with the same id is a [tool error](#tool-errors).

#### clear_test_data

Only on `/mcp-test`. New ids start at 1 again afterwards.

Request:

```http
POST /mcp-test HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: clear_test_data

{
  "jsonrpc": "2.0",
  "id": 9,
  "method": "tools/call",
  "params": {
    "name": "clear_test_data",
    "arguments": {},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 9,
  "result": {
    "resultType": "complete",
    "content": [{"type": "text", "text": "\"Cleared.\""}],
    "isError": false,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

The extra quotes are deliberate. The agent parses every successful `text` as JSON, so a plain string has to be JSON too.

## Errors

There are three kinds, and the difference is who has to deal with them:

| Kind | Looks like | Who sees it |
| --- | --- | --- |
| HTTP error | A status and no body | The client's HTTP code |
| JSON-RPC error | `error` with a `code` | The MCP client |
| Tool error | Status 200, a normal `result` with `isError: true` | The model, which can fix its call and try again |

The server checks in this order and stops at the first failure:

| # | Problem | Status | Code |
| --- | --- | --- | --- |
| 1 | [`Origin` is set, or the host isn't local](#403-not-local) | 403 | None |
| 2 | [Not a POST](#405-not-a-post) | 405 | None |
| 3 | [No such path](#404-no-such-path) | 404 | None |
| 4 | [Body isn't JSON](#-32700-parse-error) | 400 | -32700 |
| 5 | [JSON, but not one valid request](#-32600-invalid-request) | 400 | -32600 |
| 6 | [`params` or `_meta` isn't an object](#-32602-invalid-params) | 400 | -32602 |
| 7 | [Header missing or doesn't match the body](#-32020-header-mismatch) | 400 | -32020 |
| 8 | [Required `_meta` field missing](#-32602-missing-_meta-field) | 400 | -32602 |
| 9 | [Version not supported](#-32022-unsupported-version) | 400 | -32022 |
| 10 | [Method not found](#-32601-method-not-found) | 404 | -32601 |
| 11 | [Bad cursor, or `arguments` isn't an object](#-32602-invalid-params) | 400 | -32602 |
| 12 | [Unknown tool](#-32602-unknown-tool) | 200 | -32602 |
| 13 | [The tool ran into a problem](#tool-errors) | 200 | None, `isError: true` |
| Any | [A bug in the server](#-32603-internal-error) | 500 | -32603 |

### HTTP errors with no body

`app.rb` sends all three of these.

#### 403: not local

Any `Origin` header is refused, and so is any host other than `127.0.0.1` or `localhost`.

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Origin: https://evil.example
```

```http
POST /mcp HTTP/1.1
Host: evil.example
```

Both get:

```http
HTTP/1.1 403 Forbidden
Content-Length: 0
```

#### 405: not a POST

An older client may send `GET` to open a stream or `DELETE` to end a session. Any path gets this answer.

```http
GET /mcp HTTP/1.1
Host: 127.0.0.1:9292
Accept: text/event-stream
```

```http
HTTP/1.1 405 Method Not Allowed
Allow: POST
Content-Length: 0
```

#### 404: no such path

This has no body. A [method you don't have](#-32601-method-not-found) is also a 404, but with a JSON-RPC error in it.

```http
POST /nope HTTP/1.1
Host: 127.0.0.1:9292
```

```http
HTTP/1.1 404 Not Found
Content-Type: text/html
Content-Length: 0
```

### JSON-RPC errors

#### -32700: parse error

The body isn't valid JSON, or it's empty. There is no `id` in the reply because the server couldn't read one.

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/list

{"jsonrpc": "2.0", "id": 20, "method": oops
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "error": {"code": -32700, "message": "Parse error"}
}
```

#### -32600: invalid request

A list of requests, which MCP doesn't allow:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/list

[{"jsonrpc": "2.0", "id": 21, "method": "tools/list"}]
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "error": {"code": -32600, "message": "Expected one request with an id."}
}
```

A notification, which is a message with no `id`. This server doesn't accept any:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: notifications/initialized

{
  "jsonrpc": "2.0",
  "method": "notifications/initialized"
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "error": {"code": -32600, "message": "Expected one request with an id."}
}
```

These bodies get the same reply:

| Body | `id` in the reply |
| --- | --- |
| `"hello"`, `42` or `null` | Left out |
| `"id": null` | Left out |
| `"id"` is a decimal, boolean, list or object | Left out |
| `"jsonrpc"` is missing or isn't `"2.0"` | The request's `id`, if it's valid |
| `"method"` is missing or isn't a string | The request's `id`, if it's valid |

#### -32020: header mismatch

`Mcp-Method` doesn't match the body:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call

{
  "jsonrpc": "2.0",
  "id": 22,
  "method": "tools/list",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 22,
  "error": {
    "code": -32020,
    "message": "Header mismatch: Mcp-Method is \"tools/call\" but the body says \"tools/list\". This server speaks MCP 2026-07-28 only."
  }
}
```

`Mcp-Name` doesn't match the body:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: list_tasks

{
  "jsonrpc": "2.0",
  "id": 23,
  "method": "tools/call",
  "params": {
    "name": "delete_task",
    "arguments": {"id": 1},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 23,
  "error": {
    "code": -32020,
    "message": "Header mismatch: Mcp-Name is \"list_tasks\" but the body says \"delete_task\". This server speaks MCP 2026-07-28 only."
  }
}
```

`MCP-Protocol-Version` is missing:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
Mcp-Method: tools/list

{
  "jsonrpc": "2.0",
  "id": 24,
  "method": "tools/list",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 24,
  "error": {
    "code": -32020,
    "message": "Header mismatch: MCP-Protocol-Version is nil but the body says \"2026-07-28\". This server speaks MCP 2026-07-28 only."
  }
}
```

The other cases look the same, with only the message changed:

| Problem | `message` starts with |
| --- | --- |
| `Mcp-Method` missing | `Header mismatch: Mcp-Method is nil but the body says "tools/list".` |
| `Mcp-Name` missing | `Header mismatch: Mcp-Name is nil but the body says "list_tasks".` |
| `params.name` missing | `Header mismatch: Mcp-Name is "list_tasks" but the body says nil.` |
| Version header and body disagree | `Header mismatch: MCP-Protocol-Version is "2025-11-25" but the body says "2026-07-28".` |

**An older client's `initialize`** also lands here, because it doesn't send `Mcp-Method`. The message names the version this server speaks, which may be the only clue its user gets:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream

{
  "jsonrpc": "2.0",
  "id": 0,
  "method": "initialize",
  "params": {
    "protocolVersion": "2025-11-25",
    "capabilities": {},
    "clientInfo": {"name": "older-client", "version": "1.0.0"}
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 0,
  "error": {
    "code": -32020,
    "message": "Header mismatch: Mcp-Method is nil but the body says \"initialize\". This server speaks MCP 2026-07-28 only."
  }
}
```

#### -32602: missing `_meta` field

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/list

{
  "jsonrpc": "2.0",
  "id": 25,
  "method": "tools/list",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 25,
  "error": {"code": -32602, "message": "Missing from _meta: clientCapabilities"}
}
```

| Problem | `message` |
| --- | --- |
| `protocolVersion` missing from the body, but the header is there | `Missing from _meta: protocolVersion` |
| Both missing, or no `_meta`, or no `params` | `Missing from _meta: protocolVersion, clientCapabilities` |

`"clientCapabilities": {}` is fine. It's empty, not missing.

#### -32022: unsupported version

The header and body agree with each other, but on a version this server doesn't speak. `data` is required.

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 1900-01-01
Mcp-Method: tools/list

{
  "jsonrpc": "2.0",
  "id": 26,
  "method": "tools/list",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "1900-01-01",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 26,
  "error": {
    "code": -32022,
    "message": "Unsupported protocol version",
    "data": {"supported": ["2026-07-28"], "requested": "1900-01-01"}
  }
}
```

#### -32601: method not found

The status is 404, not 400. This covers real MCP methods this server doesn't offer, like `resources/list` and `prompts/list`.

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: resources/list

{
  "jsonrpc": "2.0",
  "id": 27,
  "method": "resources/list",
  "params": {
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 404 Not Found
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 27,
  "error": {"code": -32601, "message": "Method not found: resources/list"}
}
```

#### -32602: invalid params

The server never sends a `nextCursor`, so any `cursor` is a bad one:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/list

{
  "jsonrpc": "2.0",
  "id": 28,
  "method": "tools/list",
  "params": {
    "cursor": "abc",
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 28,
  "error": {"code": -32602, "message": "Invalid cursor"}
}
```

`arguments` isn't an object:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: complete_task

{
  "jsonrpc": "2.0",
  "id": 29,
  "method": "tools/call",
  "params": {
    "name": "complete_task",
    "arguments": [1],
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 29,
  "error": {
    "code": -32602,
    "message": "Invalid params for tools/call: 'arguments' must be an object"
  }
}
```

`params` or `_meta` isn't an object. This is checked before the headers, because the server can't compare them with a body it can't read:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/list

{
  "jsonrpc": "2.0",
  "id": 29,
  "method": "tools/list",
  "params": [1]
}
```

Response:

```http
HTTP/1.1 400 Bad Request
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 29,
  "error": {"code": -32602, "message": "Invalid params: 'params' must be an object"}
}
```

For `"_meta": "x"`, the message is `Invalid params: '_meta' must be an object`. A `null` for `params`, `_meta` or `arguments` counts as missing.

#### -32602: unknown tool

Status 200, with an `error` instead of a `result`. Asking `/mcp` for the test-only tool is the case that matters most:

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: clear_test_data

{
  "jsonrpc": "2.0",
  "id": 30,
  "method": "tools/call",
  "params": {
    "name": "clear_test_data",
    "arguments": {},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 30,
  "error": {"code": -32602, "message": "Unknown tool: clear_test_data"}
}
```

If `Mcp-Name` and `params.name` are both missing, the message is `Unknown tool: ` with no name.

#### -32603: internal error

The code raised something it didn't expect, or the database is locked or has no tables. The server prints the error and its backtrace in its own terminal, and the reply doesn't say what went wrong.

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: list_projects

{
  "jsonrpc": "2.0",
  "id": 31,
  "method": "tools/call",
  "params": {
    "name": "list_projects",
    "arguments": {},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 500 Internal Server Error
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 31,
  "error": {"code": -32603, "message": "Internal error"}
}
```

### Tool errors

The request was fine and the tool exists, but the tool couldn't do what was asked. Unlike a successful call, `text` is a plain sentence, not JSON.

Request:

```http
POST /mcp HTTP/1.1
Host: 127.0.0.1:9292
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2026-07-28
Mcp-Method: tools/call
Mcp-Name: complete_task

{
  "jsonrpc": "2.0",
  "id": 40,
  "method": "tools/call",
  "params": {
    "name": "complete_task",
    "arguments": {"id": 99},
    "_meta": {
      "io.modelcontextprotocol/protocolVersion": "2026-07-28",
      "io.modelcontextprotocol/clientInfo": {"name": "example-client", "version": "1.0.0"},
      "io.modelcontextprotocol/clientCapabilities": {}
    }
  }
}
```

Response:

```http
HTTP/1.1 200 OK
Content-Type: application/json

{
  "jsonrpc": "2.0",
  "id": 40,
  "result": {
    "resultType": "complete",
    "content": [
      {"type": "text", "text": "No task with id 99. Call list_tasks to see valid ids."}
    ],
    "isError": true,
    "_meta": {"io.modelcontextprotocol/serverInfo": {"name": "tasks", "version": "0.1.0"}}
  }
}
```

Every tool error has exactly that shape. Only `arguments` and `text` change.

**create_project**

| `arguments` | `text` |
| --- | --- |
| `{"name": ""}` or `{"name": "  "}` | `Name can't be blank.` |
| `{"name": "newsletter LAUNCH"}` | `A project named "newsletter LAUNCH" already exists. Call list_projects to find its id.` |

**create_task**

| `arguments` | `text` |
| --- | --- |
| `{"title": ""}` or `{"title": "  "}` | `Title can't be blank.` |
| `{"title": "Learn MCP", "due_on": "friday"}` | `due_on must be a real date like 2027-01-05.` |
| `{"title": "Learn MCP", "due_on": "2027-02-30"}` | `due_on must be a real date like 2027-01-05.` |
| `{"title": "Learn MCP", "project_id": 99}` | `No project with id 99. Call list_projects to see valid ids.` |
| `{"title": "Learn MCP", "parent_id": 99}` | `No task with id 99. Call list_tasks to see valid ids.` |

**list_tasks**

| `arguments` | `text` |
| --- | --- |
| `{"status": "banana"}` | `status must be open, done or all, not "banana".` |

**complete_task** and **delete_task**

| `arguments` | `text` |
| --- | --- |
| `{"id": 99}` | `No task with id 99. Call list_tasks to see valid ids.` |
| `{"id": 1}`, `delete_task` only, when task 1 has subtasks | `Task 1 has subtasks. Delete those first.` |

**Any tool: arguments that don't fit its `inputSchema`**

The spec puts these here, not under -32602, so the model can correct itself.

| Problem | Example | `text` |
| --- | --- | --- |
| Required argument missing | `complete_task` with `{}` | `Missing required argument: id.` |
| Wrong type, including `null` | `complete_task` with `{"id": "one"}` | `id must be an integer.` |
| Wrong type, including `null` | `create_task` with `{"title": 5}` | `title must be a string.` |
| Argument the tool doesn't have | `create_task` with `{"title": "Learn MCP", "due": "2027-01-05"}` | `Unknown argument: due. create_task takes title, due_on, project_id, parent_id.` |
| Any argument, when the tool takes none | `list_projects` with `{"name": "Newsletter"}` | `Unknown argument: name. list_projects takes no arguments.` |

The server checks types before the database sees them, because SQLite accepts `{"title": 5}` and saves it as `"5"`.

## Errors this server never sends

- **-32021, missing client capability.** It's for tools that need something from the client, such as asking the user a question. None of these do.
- **Anything for `notifications/cancelled`.** Over HTTP, a client cancels by closing the connection.

## Choices

The spec doesn't settle these, so this is what the server does:

| Choice | Why |
| --- | --- |
| 400 for a bad cursor, and for `params`, `_meta` or `arguments` that isn't an object | Matches the other malformed requests. The spec gives the code but no status. |
| 500 for -32603 | It's the server's fault. The spec gives no status. |
| Unknown arguments are refused, with `additionalProperties: false` on every tool | Otherwise a misspelled `due` creates a task with no date and nobody notices. |
| Completing a finished task keeps the first `completed_at` | Calling it twice should be safe, and the first time is the true one. |
| Projects are newest first | You usually want the one you just made. |
| Tasks with no due date go last | "Soonest due first" would be misleading if they came before the dated ones. |
| Timestamps like `2026-12-25 08:38:48 -0500` | It's how Ruby turns a time into JSON. |

## Sources

- [Streamable HTTP](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http): headers and statuses
- [Base protocol](https://modelcontextprotocol.io/specification/2026-07-28/basic): ids, `_meta` and error codes
- [Versioning](https://modelcontextprotocol.io/specification/2026-07-28/basic/versioning): unsupported versions and older clients
- [Discovery](https://modelcontextprotocol.io/specification/2026-07-28/server/discover)
- [Tools](https://modelcontextprotocol.io/specification/2026-07-28/server/tools)
- [Schema](https://modelcontextprotocol.io/specification/2026-07-28/schema)
