# Design of R6 Working together

Requirement: [R06-working-together.md](R06-working-together.md). Names of fields, messages and files are proposals.

## In short

| Case | Way |
|---|---|
| lead the person to another portlet | an address, see [R3](R03-addresses-and-navigation_design.md) |
| the same choice in all portlets | shared selection |
| use what another portlet offers, and get an answer | a service |
| tell that something happened | an event |

Events and services are named in `portlet.json`, so it stays visible who relies on whom.

## Contracts

A contract describes a service and its events: the questions, the answers and the content of each event. It is a Dart package of its
own, such as `example_connection_contract`.

```mermaid
flowchart LR
  M[Machines] -- offers --> C[example_connection_contract]
  J[Jobs] -- uses --> C
```

- The portlet that offers and the portlets that use it depend on the contract, never on each other.
- [TypeSpec](https://typespec.io) is the recommended language for it. The package holds the TypeSpec file and the Dart code made from
  it, so who only uses the contract needs no TypeSpec.
- The portal does not know how a contract is written. It checks the versions alone.

### Versions

[Semantic versioning](https://semver.org) holds for every contract:

| Change | Version | Others |
|---|---|---|
| wording | 1.2.0 → 1.2.1 | nothing to do |
| a new optional field, question or event | 1.2.0 → 1.3.0 | run on unchanged |
| a field is removed or renamed, or means something else | 1.3.0 → 2.0.0 | have to be adapted |

Two rules keep this true. The contract's build checks a new version against the last one.

- An unknown field or value is ignored.
- A new field is always optional.

### What the portal checks

| Case | Fits when | Otherwise |
|---|---|---|
| service | the version offered is in the range under `needs`: `1.4.0` fits `^1.2.0`; `1.1.0` and `2.0.0` do not | the portal says so at its start and names both portlets |
| event | the type is the same, and so the main version | the listener gets nothing |

A portlet can offer two main versions side by side, so the others need not change at the same time.

## Shared selection

A small list of names and values that the portal keeps, such as `project = website`.

| Message | From | Meaning |
|---|---|---|
| `setContext(name, value)` | portlet | set a value |
| `context(name, value)` | portal | a value changed |

- The host app defines the names, under `context` in `portal.json`. The portal does not understand the values.
- Subject data and secrets never go there.

## Events

An event has an envelope of five fields. Their names and meanings are those of [CloudEvents](https://cloudevents.io), an open standard
for events between systems. The envelope is described once, in `portdeck_api`; the content of each event stands in its
[contract](#contracts).

```mermaid
sequenceDiagram
  participant M as Machines
  participant Portal
  participant W as Jobs
  participant O as Orders
  M->>Portal: publish(event)
  Portal->>Portal: checks source and type
  Portal->>W: event(event)
  Note over O: does not listen, gets nothing
```

### Example

```json
{
  "type": "org.example.machine.added",
  "source": "org.example.machines",
  "subject": "m7",
  "data": { "id": "m7", "name": "Build box" }
}
```

| Field | Needed | Meaning |
|---|---|---|
| `type` | yes | what happened; listeners choose by it |
| `source` | yes | the `id` of the portlet that sends it, or of the app for a control |
| `subject` | no | what it is about |
| `time` | no | when it happened |
| `data` | no | the content, as JSON |

The other fields of CloudEvents are left out, since an event stays inside one program: `id` finds events that are delivered twice, and
`specversion` and `datacontenttype` always have the same value. A portlet that sends an event on to a server adds them and has a valid
CloudEvent.

### Sending and listening

Each portlet names the types in `portlet.json`:

```json
"sends": [ "org.example.machine.added" ],
"listens": [ { "type": "org.example.machine.removed" }, { "type": "org.example.stop", "wakes": true } ]
```

| Message | From | Meaning |
|---|---|---|
| `publish(event)` | portlet | something happened |
| `event(event)` | portal | passed on to every portlet that listens to its type |

### Rules

| Topic | Rule |
|---|---|
| Who gets it | the portal keeps a list of who listens to which type, and passes it on to those alone |
| Name of a type | begins with the domain of whoever defined it, not with the `id` of the sender, so several portlets can send the same one |
| Version | the main version stands in the type from 2 on, such as `org.example.machine.added.v2`, see [Contracts](#contracts) |
| Checks | the portal refuses and logs an event whose `source` is not the sender or whose `type` the sender did not name |
| Sender | listeners go by `type`, never by `source`, or they would depend on one portlet |
| Content | the portal does not understand `data` |
| Not loaded | gets nothing; it reads its data when it starts, so it misses nothing. With `wakes` the portal loads it first and then passes the event on |
| Answer | there is none; who needs one uses a service |
| Secrets | never go into an event, since any portlet can listen |
| Events from a server | a portlet can pass them on, with its own `id` as `source` |

The test portal shows all events, and who sends and listens.

## Services

A service has no pages of its own. A portlet offers it, others use it, and the portal only brings both together.

```json
"offers": [ { "service": "org.example.connection", "version": "1.4.0" } ]
```

```json
"needs": [ { "service": "org.example.connection", "version": "^1.2.0" } ]
```

- The name begins with a domain, as an event's does. A portlet names the service it needs, never the portlet that offers it.
- The portal looks up in the `portlet.json` files who offers it. If that portlet is not loaded, the portal loads it first.
- If nobody offers the service in a fitting version, or it cannot be loaded, the portal says so to the one that asked.

### Three ways to talk

| Way | For | Example |
|---|---|---|
| `call` and `answer` | a question with one answer | which machines are there? |
| stream | data over a longer time, in both directions | a connection to a machine |
| event | news for everybody who wants it | the connection to a machine is lost |

A service remembers nothing about the one that asks: each `call` carries all it needs. What changes later comes as an event.

### Messages

| Message | From | Meaning |
|---|---|---|
| `call(service, id, method, data)` | portlet | a question; `id` is its number |
| `answer(id, data, error)` | the offering portlet | the answer, or what went wrong |
| `openStream(service, id, method, data)` | portlet | open a stream |
| `write(id, bytes)` | both | data on the stream |
| `closeStream(id, error)` | both | the end, with the reason if it is a fault |

A `call` without an answer ends after a time limit with an error from the portal.

### Example: a connection breaks and comes back

```mermaid
sequenceDiagram
  participant J as Jobs
  participant Portal
  participant M as Machines
  J->>Portal: call(connection, list)
  Portal->>M: call(connection, list)
  M-->>J: answer: m7, Build box, connected
  J->>M: openStream(connection, m7)
  Note over M: the line breaks
  M-->>J: closeStream(error)
  M->>Portal: event connection.lost, m7
  Portal->>J: event connection.lost, m7
  Note over J: shows "not connected"
  M->>Portal: event connection.recovered, m7
  Portal->>J: event connection.recovered, m7
  J->>M: openStream(connection, m7)
```

- All messages go through the portal; the picture shortens some of them.
- The user of a stream learns of the break by the closed stream, all others by the event.
- A broken stream does not come back by itself. The portlet opens a new one after `connection.recovered`.
- A portlet that is loaded later asks for the state with `call`, since it missed the events before.
- The events name what happened, not the technique behind it. So the connection can be made in another way without a change for the
  listeners.

### No sockets between portlets

All run in one process, so none is needed, and both kinds have a drawback:

- **Unix sockets:** on Windows a [known fault](https://github.com/dart-lang/sdk/issues/65205) can crash the whole computer.
- **Local network ports:** every account of the computer reaches them.

**Not verified:** streams through the API.
