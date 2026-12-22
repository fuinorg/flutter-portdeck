# Design of R5 Inbox and notifications

Requirement: [R05-inbox-and-notifications.md](R05-inbox-and-notifications.md). Names of fields, messages and files are proposals.

## In short

A notification is an event, see [R6](R06-working-together_design.md). The inbox listens to it and draws it. The portal knows nothing of
notifications; it only passes the events on.

```mermaid
sequenceDiagram
  actor P as Person
  participant M as Machines
  participant Portal
  participant I as Inbox
  M->>Portal: notification
  Portal->>I: notification
  I->>P: shows the row, folded
  P->>I: opens the row
  I->>P: shows text, sections and buttons
  P->>I: presses "Clean up"
  I->>Portal: notification.action
  Portal->>M: notification.action
  M->>Portal: notification.gone
  Portal->>I: notification.gone
  I->>P: removes the row
```

## The inbox as a portlet

It has a `portlet.json` like any other:

```json
{
  "id": "org.fuin.portdeck.inbox",
  "name": "Inbox",
  "start": "with-app",
  "menu": { "id": "inbox", "label": "Inbox", "icon": "inbox", "opens": "inbox:all", "count": "open" },
  "opens": [ { "address": "inbox", "view": "list" } ],
  "sends": [ "org.fuin.portdeck.notification.action" ],
  "listens": [
    { "type": "org.fuin.portdeck.notification", "wakes": true },
    { "type": "org.fuin.portdeck.notification.gone" }
  ]
}
```

| Topic | How |
|---|---|
| Menu | an item of its own, with the number of open notifications; the app decides its place |
| Start | with the app, so the number is right at once |
| One notification | has an address, such as `inbox:org.example.machines/disk-m7`; it opens the list with that one unfolded |
| Operating system | the inbox itself shows urgent ones there |
| Order | by `urgency`, then by the time the notification arrived, newest first; a changed one keeps its time |
| Nothing to show | the page says so |
| Another inbox | an app brings a portlet that listens to the same events, and leaves this one out |
| No inbox | the events reach nobody; the portlets need no change |

## Events

| Type | From | Meaning |
|---|---|---|
| `org.fuin.portdeck.notification` | any portlet | new, or changed if the same sender used this `subject` before |
| `org.fuin.portdeck.notification.gone` | the same portlet | its reason is gone |
| `org.fuin.portdeck.notification.action` | the inbox | a button was pressed |

- `subject` is the notification's number. It is unique for its sender.
- The inbox listens with `wakes`, so nothing is lost before it is loaded.
- After a restart the inbox is empty. Each portlet that has something to say sends it again when it starts.

## Example

The `data` of a notification:

```json
{
  "icon": "disk",
  "title": "Disk almost full",
  "urgency": "high",
  "text": "**Build box** has only 4 GB left. [Show the disk](machine:m7?section=disk)",
  "sections": [
    { "icon": "folder", "title": "Largest folders", "text": "| Folder | Size |\n|---|---|\n| cache | 80 GB |" },
    { "icon": "warning", "title": "What happens next", "text": ":warning: Builds stop at 1 GB." }
  ],
  "actions": [ { "label": "Clean up", "icon": "broom", "does": "clean-up" } ]
}
```

The `data` of the press on its button:

```json
{ "portlet": "org.example.machines", "does": "clean-up" }
```

## Fields

| Field | Meaning |
|---|---|
| `icon` | in front of the row, see [R7](R07-look-and-language_design.md#icons) |
| `title` | the row |
| `urgency` | `low`, `normal` or `high`; the inbox chooses the color by it |
| `text` | Markdown, shown as soon as the row is opened |
| `sections` | parts with `icon`, `title` and `text` of their own, closed at first; `"open": true` opens one at once |
| `actions` | buttons below the text, each with `label`, `icon` and `does` |

## Folding

| Level | At first |
|---|---|
| the notification | only the row |
| a section | only its title |

The inbox remembers what is open by `subject` and the section's title, also when the notification changes.

## Markdown

| Allowed | Not allowed |
|---|---|
| headings, lists, tables, emphasis, code | HTML |
| links | pictures from the internet |
| icons as `:name:` | |

- A link to an address opens it in the app. A link to the internet shows its target first and opens the browser.
- Buttons never stand in the text, so no text can look like one.
- Input fields, running progress bars and charts are not possible. A link leads to the portlet's page for them.

## A press on a button

1. The inbox turns the button off and sends `notification.action`.
2. The portlet named in `portlet` acts; all others ignore the event.
3. It sends the notification again with what changed, or `notification.gone`.
