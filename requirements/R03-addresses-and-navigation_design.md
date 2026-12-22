# Design of R3 Addresses and navigation

Requirement: [R03-addresses-and-navigation.md](R03-addresses-and-navigation.md). Names of fields, messages and files are proposals.

## In short

A link is a text, the address. The portal reads only its first part, finds the portlet that opens it, and passes the address on.

## Address

`order:4711?section=payments`

| Part | Example | Read by |
|---|---|---|
| kind | `order` | the portal |
| what to show | `4711` | the portlet |
| place on the page | `section=payments` | the portlet |

## Who opens what

Each portlet names its kinds in `portlet.json`:

```json
"opens": [
  { "address": "organizations", "view": "list" },
  { "address": "project", "view": "project" }
]
```

If two portlets open the same kind, `openWith` in `portal.json` decides, see [R14](R14-app-definition_design.md).

## Messages

| Message | From | Meaning |
|---|---|---|
| `canOpen(kind)` | portlet | whether any portlet opens this kind |
| `open(address)` | portlet | open it |
| `show(address)` | portal | show this address in the page view |
| `place(address, title)` | portlet | what is shown now, for the history and the toolbar |
| `mayLeave`, `save`, `discard` | portal | see [Objection](#objection-before-leaving) |

## Objection before leaving

The same steps serve a change of page and the closing of the app. Only who is asked differs: the portlet of the page, or all loaded
ones.

```mermaid
sequenceDiagram
  actor P as Person
  participant Portal
  participant Portlets
  P->>Portal: closes the app
  Portal->>Portlets: mayLeave(app)
  Portlets-->>Portal: yes, or what is open
  alt nothing is open
    Portal->>Portal: closes
  else something is open
    Portal->>P: one dialog with everything open
    P->>Portal: Save, Discard or Cancel
    Portal->>Portlets: save or discard
    Portlets-->>Portal: done, or what went wrong
    Portal->>Portal: closes, or stays and says why
  end
```

| Message | From | Meaning |
|---|---|---|
| `mayLeave(reason)` | portal | may I leave? The reason is `page` or `app` |
| `leaveAnswer(open)` | portlet | the open entries, each with a text such as "Order 4711 is not saved"; none means yes |
| `save`, `discard` | portal | what the person chose |
| `left(error)` | portlet | done, or what went wrong |

| Case | What happens |
|---|---|
| Cancel | nothing changes, the app stays |
| saving fails | the app stays and names the reason |
| a portlet does not answer within some seconds | the portal names it and offers "Close anyway" |
| a portlet blocks the drawing thread | the whole window stands still, so the portal cannot ask; see [R9](R09-faults_design.md) |
| the computer shuts down | the system may end the app before anybody answered |

## History

The portal keeps the addresses of all portlets in one list, for back and forward, and stores the last one for the next start.
