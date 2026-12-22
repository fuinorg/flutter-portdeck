# Design of R2 Menu

Requirement: [R02-menu.md](R02-menu.md). Names of fields, messages and files are proposals.

## In short

The menu stands in `portlet.json`: one main item, and the items below it. The portal draws the static ones at once. Items that depend
on data follow a pattern in the file. The portal asks the portlet for the values each time such an item is opened, and the portlet
tells it when they changed.

```mermaid
sequenceDiagram
  actor P as Person
  participant Portal
  participant Portlet
  Portal->>Portal: reads portlet.json, draws the menu
  P->>Portal: opens "Organizations"
  Portal->>Portlet: list(projects)
  Portlet-->>Portal: items(projects, entries)
  Portal->>P: shows an item for each project
  Portlet-->>Portal: items(projects, entries), after a change
  Portal->>P: redraws what differs
```

## Example

```json
{
  "id": "org.example.organizations",
  "api": 1,
  "menu": {
    "id": "organizations", "label": "Organizations", "icon": "domain", "opens": "organizations:all", "count": "total",
    "items": [
      {
        "each": "projects", "id": "project/{project}", "label": "{name}", "opens": "project:{project}",
        "items": [
          { "id": "project/{project}/members", "label": "Members", "opens": "project:{project}?section=members" }
        ]
      }
    ]
  }
}
```

The person sees:

```
Organizations   2
  Website
    Members
  Shop
    Members
```

## Fields of an item

| Field | Meaning |
|---|---|
| `id` | the item's lasting name, unique within its portlet |
| `label`, `icon` | what the person sees |
| `opens` | the address a press opens, see [R3](R03-addresses-and-navigation_design.md) |
| `items` | the items below it |
| `each` | one item for each entry of a list the portlet supplies |
| `parent` | only for an item below another portlet's item: that item's address, such as `machine:{id}` |
| `count`, `badge` | the name of a value the portlet supplies |
| `order`, `startsOpen` | place among its neighbors, opened at first or not |

## Messages

| Message | From | When |
|---|---|---|
| `list(name, values)` | portal | each time an item with such a list below it is opened: which entries are there now? |
| `items(name, values, entries)` | portlet | as the answer, and unasked at every change of that list |
| `value(name, value)` | portlet | a number or mark changed |
| `menu(definition)` | portlet | the menu itself changed; same format as in the file, valid until the app ends |

## Order and lines

They belong to the app, since no portlet knows the others. They stand under `menu` in `portal.json`, see
[R14](R14-app-definition_design.md).

## Taking a change

1. The portal checks a new definition whole. A faulty one is logged and not taken.
2. It compares old and new items by `id`.
3. It redraws only what differs, so opened items, selection and scroll position stay.

## Long lists

With hundreds of entries a menu is of no use. The portlet then supplies the last used ones and has a static item "All projects" that
opens a page with a list and a search.
