# Design of R1 Portlets and the host app

Requirement: [R01-portlets-and-host-app.md](R01-portlets-and-host-app.md). Names of fields, messages and files are proposals.

## In short

A portlet is a folder with a native library and a file `portlet.json`. The portal reads the file, checks it, and loads the library
into the running app. Portal and portlet talk through a small C interface.

```mermaid
flowchart LR
  A[Portal starts] --> B[Reads each portlet.json]
  B --> C{Fits and is trusted?}
  C -- no --> D[Left out, with the reason]
  C -- yes --> E[Draws its menu]
  E --> F{start}
  F -- with-app --> H[Loaded at once]
  F -- on-open --> G[Loaded at the first use]
```

## Package

| Part | Content |
|---|---|
| Folder | one for each version of a portlet; `portal.json` names the places the portal looks in, see [R14](R14-app-definition_design.md) |
| Library | the portlet, with its own Flutter engine |
| Assets | pictures, fonts, texts |
| `portlet.json` | see below |
| `signature.json` | see [R10](R10-security_design.md) |

| Field in `portlet.json` | Meaning |
|---|---|
| `id` | who it is, see below |
| `name` | what the person sees |
| `version` | the portlet's version |
| `maker`, `license`, `website` | shown in the information about the app, see [R13](R13-toolbar-and-status-line_design.md#about) |
| `library` | the file to load |
| `start` | when to load it |
| API version, Flutter version | what it was built with; both must fit the app |
| `settings`, `help` | `true` if it has a view of that kind, see [R4](R04-page-area_design.md) |
| `menu` | see [R2](R02-menu_design.md) |
| `opens` | see [R3](R03-addresses-and-navigation_design.md) |
| `actions` | see [R13](R13-toolbar-and-status-line_design.md) |
| `sends`, `listens`, `offers`, `needs` | see [R6](R06-working-together_design.md) |

## Identifier

The `id` is a domain of the maker, written backwards, and a name: `org.example.machines`.

- It never changes, also not with a new version. Settings and the order of the menu hang on it.
- Two versions with the same `id` are the same portlet; the newest fitting one is used.
- If two different makers use the same `id`, their signatures differ. The portal then starts neither and says why.

## Start

| `start` | Loaded | For |
|---|---|---|
| `with-app` | at the start of the app, without a visible page | portlets that notify on their own, or show a number in the menu right away |
| `on-open` (default) | when one of its pages, or a menu item with `each`, is first opened, one of its actions is first used, an event it wakes for is sent, or another portlet asks for its service | all others, since each loaded portlet costs memory |

- A number or mark in the menu shows only once its portlet runs.
- While the app is closed, no portlet notifies.

## Updates

- The portal picks the newest fitting version at its start and keeps the one before.
- Each version has a folder of its own, since Windows locks the file of a loaded library.

## No unloading

A loaded portlet stays loaded until the app ends. One that is not needed is hidden. Unloading is possible, but:

- **Linux:** the memory is not given back. Each unloading and loading again costs about 90 MB.
- **Linux:** closing a portlet while it draws ended the whole prototype in 6 of 12 runs with an animation (Flutter 3.47.0). With
  3.47.2 and the present shell 160 of 160 quits with an animation were clean; why the prototype ended was not found.
- **Wayland:** opening a portlet again after closing it ends the whole app, unless a call inside Flutter is suppressed.

## Interface

It names nothing of Flutter. Messages are JSON with a field `type`. A Dart package wraps it, so a portlet's author writes Dart alone.

| Function | Meaning |
|---|---|
| `create(folder, callback)` | starts the portlet, without a view |
| `openView(kind, address, parent)` | opens a view and returns its number |
| `resizeView(view, width, height)` | gives a view its size |
| `closeView(view)` | closes a view |
| `send(message)` | a message to the portlet; the callback carries the other direction |
| `close()` | cleans up; called only when the app ends |

## Built into the app

The Dart package offers the same functions to a portlet that is an ordinary dependency of the host app. The portlet's code does not
differ.

## Checking the independence

A small tool in `portdeck_api` runs in the portlet's own build. It goes through all packages the portlet uses.

| It fails on | Because |
|---|---|
| `portdeck` | only `portdeck_api` is allowed |
| a package that brings a `portlet.json` | that is another portlet; its name need not be known |

- **Not enforced:** a team adds the tool itself. The portal cannot know how a portlet was built.
- **Not found:** hidden knowledge, such as reading another portlet's files.
- **Given anyway on the desktop:** a loaded portlet has its own engine and cannot call another one's Dart code directly.

## Measured

With Flutter 3.47.0 and two portlets in one native window, see the [prototype](../poc/README.md):

| Finding | Seen on |
|---|---|
| Two portlets run side by side, each with its own engine | Linux, Windows, macOS |
| Each loaded portlet costs 105 to 165 MB of memory | Linux |
| Each loaded portlet costs 34 to 40 MB of memory | macOS |
| An engine runs a portlet's own code only through an internal method of Flutter; without it the portlet shows the host app | macOS |
| Loaded libraries of other makers probably need the entitlement `com.apple.security.cs.disable-library-validation` | macOS |
| A portlet's backend can be a library in the same process, tried with Rust: 0.2 to 0.4 MB, and no more memory than a portlet without it | Linux, Windows, macOS |
| Impeller must be off, or the window stands still for more than 3 seconds while a portlet loads | Windows |
| An engine starts only with a first view; a portlet started `with-app` needs one that is never shown | Linux |

**Not verified:** on macOS a real mouse and keyboard, and portlets signed by another maker.
