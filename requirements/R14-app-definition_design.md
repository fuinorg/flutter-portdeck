# Design of R14 App definition

Requirement: [R14-app-definition.md](R14-app-definition.md). Names of fields, messages and files are proposals.

## In short

The host app brings a file `portal.json`. It is for the app what `portlet.json` is for a portlet.

| File | Describes | Written by |
|---|---|---|
| `portal.json` | the app: look, order, toolbar, where portlets come from | the maker of the app |
| `portlet.json` | one portlet: menu, pages, actions, events | the maker of the portlet |

## Example

```json
{
  "id": "org.example.workshop",
  "name": "Workshop",
  "version": "1.0.0",
  "icon": "icon.png",
  "start": "orders:all",
  "portlets": { "folders": ["portlets"], "trustedKeys": ["keys/example.pub"] },
  "theme": { "color": "#006a6a" },
  "menu": ["org.example.orders", "org.fuin.portdeck.inbox", "---", "org.example.machines", "org.example.organizations"],
  "belowMenu": [
    { "id": "refresh", "label": "Refresh", "icon": "refresh", "sends": "org.fuin.portdeck.refresh" }
  ],
  "toolbar": [
    { "id": "stop", "label": "Stop everything", "icon": "hand", "urgent": true, "sends": "org.example.stop" },
    { "builtIn": "search" },
    { "portlets": true },
    { "builtIn": "options" },
    { "builtIn": "about" }
  ]
}
```

## Fields

| Field | Meaning |
|---|---|
| `id`, `name`, `version`, `icon` | who the app is |
| `start` | the address shown first; later the last page, see [R3](R03-addresses-and-navigation_design.md) |
| `portlets` | folders to look in and keys to trust, see [R1](R01-portlets-and-host-app_design.md) and [R10](R10-security_design.md) |
| `theme` | `color`, `font`, `textSize` (1 is usual) and `brightness` (`system`, `light` or `dark`), see [R7](R07-look-and-language_design.md) |
| `menu` | order of the main items by the portlets' `id`; `---` is a line |
| `belowMenu` | controls below the menu |
| `toolbar` | buttons from left to right |
| `context` | names of the shared selection, see [R6](R06-working-together_design.md) |
| `openWith` | which portlet opens a kind of address that several offer, see [R3](R03-addresses-and-navigation_design.md) |

## Name, icon and version

While the app runs, the title of its window is `name`, its icon in the Dock is the picture `icon`, and the settings show `version`.
Without `icon`, or if the file is no picture, the Dock keeps the icon the app was built with; the log says why.

macOS takes the rest from the app itself, before it runs: the icon and the name in Finder, the name in the menu bar, and the version
in "About". They come from the Xcode project of the host app and have to be set there as well.

## Entries of the toolbar

| Entry | Meaning |
|---|---|
| `builtIn` | a button of the portal: `search`, `options` or `about` |
| `sends` | a control, see [R13](R13-toolbar-and-status-line_design.md) |
| `portlets` | here stand the actions of all portlets, in the order of the menu |

`urgent` keeps a control visible on a narrow window. It is for few buttons only.

## Portlets that are not named

- In the menu they stand at the end.
- Their actions stand where `portlets` stands in the toolbar.
- An `id` in `menu` without such a portlet is skipped.
