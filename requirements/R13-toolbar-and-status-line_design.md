# Design of R13 Toolbar and status line

Requirement: [R13-toolbar-and-status-line.md](R13-toolbar-and-status-line.md). Names of fields, messages and files are proposals.

## In short

The portal draws the toolbar, all its buttons, and the status line. A button comes from one of three places:

| Kind | Defined in | A press | Examples |
|---|---|---|---|
| built in | the portal; the app chooses the place | what the portal does itself | find, options, about |
| control | `portal.json` of the app, see [R14](R14-app-definition_design.md) | sends an event | "Refresh", "Stop everything" |
| action | `portlet.json` of a portlet | opens an address, or is handed back to that portlet | "Watch another machine" |

The title on the left comes from the portlet that shows the page, see `place` in [R3](R03-addresses-and-navigation_design.md).

## Built in

| Name | What it does |
|---|---|
| `search` | finds and runs the actions and controls by name |
| `options` | look, language, and the settings of each portlet, see [R4](R04-page-area_design.md) |
| `about` | see [About](#about) |

## Controls

A control is an icon, a text and an event, nothing more. It belongs to no portlet.

```json
{ "id": "stop", "label": "Stop everything", "icon": "hand", "urgent": true, "sends": "org.example.stop" }
```

- A press sends the event in the form that [R6](R06-working-together_design.md) describes, with the app's `id` as `source`. Each portlet
  that listens to the type gets it.
- A portlet that must act even when it is not loaded says `wakes`, see [R6](R06-working-together_design.md).
- An event has no answer. So each portlet shows its own progress and its own errors, and asks its own questions, such as "Really stop
  everything?".
- If no portlet listens to the event, the portal leaves the control out and logs it.

## Actions

```json
"actions": [
  { "id": "add", "label": "Watch another machine", "icon": "add", "place": "toolbar", "opens": "machines:new" },
  { "id": "check", "label": "Check all machines", "place": "search", "does": "check-all" }
]
```

| Field | Meaning |
|---|---|
| `id` | the action's lasting name |
| `label`, `icon` | what the person sees |
| `place` | `toolbar`: a button, also found by name; `search`: found by name only |
| `opens` | the address a press opens |
| `does` | a name the portal hands back to the portlet, which acts |

An action has either `opens` or `does`.

| Message | From | Meaning |
|---|---|---|
| `run(id)` | portal | an action with `does` was pressed |
| `action(id, on, reason, label)` | portlet | the action is on or off, with the reason, or has another text |

1. If the portlet is not loaded yet, the portal loads it first.
2. The portal sends `run(id)`, or opens the address.
3. The button stays off until the portlet is done.

## Status line

| Message | From | Meaning |
|---|---|---|
| `status(text, level)` | portlet | its part of the status line; an empty text takes it away |

## About

The portal asks no portlet. It reads their files, so it can also name those that are not loaded.

| Shown | From |
|---|---|
| name, version, maker, license, website | `name`, `version`, `maker`, `license`, `website` in `portlet.json` |
| state: running, not started yet, or left out with the reason | the portal |
| licenses of the software in it | the file `NOTICES.Z` that Flutter's build puts into the portlet's assets |

- The app itself stands first, then the portlets in the order of the menu.
- `license` is a short name from the [SPDX list](https://spdx.org/licenses/), such as `Apache-2.0`.
- On a phone the portlets are part of the app, so Flutter's build puts the licenses of all into one file.

## Narrow windows and phones

| Part | Where |
|---|---|
| controls with `urgent` | stay in the toolbar |
| all others | in one menu behind ⋮ |
| controls below the menu | below the menu, as on a wide window |
| status line | only the most serious entry |
