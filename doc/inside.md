# How it works inside

For whoever changes Portdeck. Why it is built this way stands in [Decisions](decisions.md). What differs between the systems, and
which internal parts of Flutter each depends on, stands in the READMEs of the native side for
[macOS](../packages/portdeck_api/macos/README.md), [Linux](../packages/portdeck_api/linux/README.md) and
[Windows](../packages/portdeck_api/windows/README.md).

- [The parts](#the-parts)
- [From the start to the first page](#from-the-start-to-the-first-page)
- [Loading a portlet](#loading-a-portlet)
- [Views](#views)
- [Messages](#messages)
- [The keyboard](#the-keyboard)
- [Menu and history](#menu-and-history)
- [Leaving a page and ending the app](#leaving-a-page-and-ending-the-app)
- [Trust](#trust)
- [Notifications of the operating system](#notifications-of-the-operating-system)
- [Faults while drawing](#faults-while-drawing)
- [Where the systems differ](#where-the-systems-differ)

## The parts

```mermaid
flowchart LR
  subgraph app [The app, one process]
    portal["Portal in Dart<br/>portdeck/lib"]
    plugin["Native side of the portal<br/>portdeck/macos, linux, windows"]
    subgraph one [Portlet]
      shell["Shell, native<br/>portlet_shell"]
      code["Its own Flutter engine<br/>and Dart code"]
    end
    inbox["Inbox, built in"]
  end
  portal -- method channel --> plugin
  plugin -- C interface --> shell
  shell -- message channel --> code
  portal --> inbox
```

| Folder | Content |
|---|---|
| `packages/portdeck_api/lib/src/` | what both sides know: `message`, `manifest` (`portlet.json`), `trust` (signatures), `theme`, and `link`, the portlet's end of the talk |
| `packages/portdeck_api/<system>/` | the shell, compiled anew for each portlet |
| `packages/portdeck_api/bin/`, `lib/src/target/` | the commands, and what a build takes on each system |
| `packages/portdeck/lib/src/` | the portal: `definition` (`portal.json`), `loader`, `trust`, `page`, `menu`, `navigation`, `events`, `theme`, `inbox` |
| `packages/portdeck/<system>/` | the native side of the portal, a Flutter plugin |
| `test_portal/` | the portal's side of the talk for one portlet, without loading anything |

The app and all portlets share one Flutter library. Each portlet has an engine and Dart code of its own. All
native calls between portal and portlet run on the main thread.

## From the start to the first page

`PortalCore.open` does this:

1. It looks through the `folders` for a `portlet.json`, one or two levels down.
2. It checks the signature of each folder, beside the drawing thread.
3. It leaves out what cannot be read, is not trusted, was built with another Flutter, or lacks its library. The reasons are kept for
   the settings. Trust comes before all else, so a stranger's portlet cannot get in the way of a trusted one with the same `id`.
4. Of each portlet it takes the newest version the person did not go back from.
5. It connects the portlets with menu, events, look and navigation, and starts those with `with-app`.
6. After the first frame it opens the last page, else `start`, else the first page of the menu. So the menu is there before a portlet
   is loaded for its page.

## Loading a portlet

Each system does the same in its own words:

1. The portal checks the signature once more, since the app may have run for days.
2. The native side loads the library, asks for the one function it exports, and compares the version of the interface.
3. `create` starts an engine with the portlet's own compiled code, without a view. The folder of the portlet and that for its data are
   the arguments of its `main`.
4. `runPortlet` calls the start function of the portlet and sends `ready`. The shell keeps messages of the portal until then, and
   `PortalLink` those of the portlet.
5. The portal sends the look first, then what waited.

If no `ready` comes within 15 seconds, the portlet counts as failed. One that comes later is taken after all.

The calls are described in [`portdeck_api.h`](../packages/portdeck_api/macos/portdeck_api.h). A library stays loaded even if the start
fails, since the system may still use parts of it. `close` is called only when the app ends.

A built-in portlet is started by `BuiltInRun` instead. It talks in the same JSON, and never at once, so nothing behaves differently.

## Views

- **The view of a loaded portlet is a native view above the whole picture of the portal.** The portal measures the area beside the
  menu and tells the native side where it is.
- **So nothing of the portal can be drawn over a page.** While the portal shows a dialog, a drawer or its settings, `Pages` hides the
  page. A new dialog or menu does that by itself if it goes through the portal's navigator, see `PageCover`.
- **A portlet has one view**, which is opened once and then hidden and shown. Settings and help are drawn in the same one.
- **A hidden view gets no new size.** Flutter would wait for a picture in the new size, and a hidden view draws none. It takes its
  size when it is shown.
- **A hidden portlet draws nothing.** `Seen` tells its Flutter that the app is hidden, and corrects what the engine says about the
  whole app.
- **The first picture:** the shell sends `drawn` when it is there. Until then the view is see-through, or hidden on Windows, so no
  black area flashes up.
- **Built-in portlets are widgets of the portal**, one above the other in `BuiltInViews`. Dialogs can stand above them.

## Messages

A message is a JSON object with a field `type`. The classes and their fields stand in
[`message.dart`](../packages/portdeck_api/lib/src/message/message.dart).

| From the portal | Meaning |
|---|---|
| `theme` | the look, at the start and at each change |
| `view` | a view was opened, or shows another kind now: page, settings or help |
| `show` | show this address in the page |
| `shown`, `hidden` | whether the view is seen |
| `focus` | whether the view has the keyboard |
| `list` | which entries are in this list of the menu? |
| `canOpenAnswer` | the answer to `canOpen` |
| `mayLeave`, `save`, `discard` | see [Leaving](#leaving-a-page-and-ending-the-app) |
| `event` | an event the portlet listens to |

| From the portlet | Meaning |
|---|---|
| `ready`, `failed` | it hears from now on; it could not start |
| `drawn` | the first picture is there; the shell sends it |
| `items`, `value`, `menu` | entries, a number or mark, a new menu |
| `canOpen`, `open`, `browse` | about links |
| `place` | what is shown now, with the title |
| `leaveAnswer`, `left` | what is open; saving or discarding is done, or why not |
| `publish` | an event for others |
| `alert`, `alertGone` | see [below](#notifications-of-the-operating-system) |
| `leave` | a key such as Tab leads out of the view. The portal does nothing with it yet |

- **What one side does not know, it ignores and logs.** So a new message or a new optional field needs no new version. `apiVersion`
  goes up only when a change breaks older portlets. A portlet for a higher version is not started.
- **The log never holds a faulty message or the `data` of an event**, which may be private. It names the type and the fault.

**Events** go through `Events`. It knows from the `portlet.json` files who listens to what, checks `type` and `source`, and loads a
listener with `wakes` first.

## The keyboard

One side has the keyboard at a time, the portal or one portlet. Flutter expects to be alone in a window, so the native side sees to
it:

1. A click gives the keyboard to the side it lands on.
2. The native side tells the portal who has it now.
3. The portal sends `focus` to the portlet that lost it, which puts its text cursor away and remembers the field. When the portlet
   gets the keyboard back, so does the field.
4. A hidden view gives the keyboard back to the portal, or keys would go to something nobody sees.

On macOS a key that nobody handled is offered to all views of the window, and a text field on the wrong side would take it.
`KeepKeysApart` in the native side prevents that. `packages/portdeck/check/check.sh keys` clicks and types on both sides to show it;
run it after each change here.

## Menu and history

- **`PortalMenu` builds the whole tree anew** at each change, from the files, the lists and the values. An item is the same as before
  if its `id` is, so open items and the selection stay. All rows have the same height, and `MenuView` keeps the first visible one in
  its place.
- **An address finds its portlet** by its kind, with `openWith` first.
- **`Navigation` keeps up to 200 addresses** in one list for all portlets. A portlet that moves to another
  place on its page makes no step of its own; a link to one does.
- **Only the portlet that has the page** can open another one, so one in the background cannot take the page away from the person.

## Leaving a page and ending the app

`Leaving` asks and shows the question.

| The person | Who is asked |
|---|---|
| goes to another portlet | nobody; the page stays as it is |
| goes to another page of a portlet | that portlet |
| closes the window or the app | all portlets that run |

```mermaid
sequenceDiagram
  actor P as Person
  participant Portal
  participant Portlets
  P->>Portal: closes the app
  Portal->>Portlets: mayLeave(app)
  Portlets-->>Portal: leaveAnswer: nothing, or what is open
  alt nothing is open
    Portal->>Portal: closes
  else something is open
    Portal->>P: one dialog with everything open
    P->>Portal: Save, Discard or Cancel
    Portal->>Portlets: save or discard
    Portlets-->>Portal: left: done, or what went wrong
    Portal->>Portal: closes, or stays and says why
  end
```

A portlet has 3 seconds to answer and 30 to save. One that does not is named, and the person can go on without it.

Each Flutter engine wants to be asked when the app ends. The native side makes sure that only that of the portal is. If it cannot,
since Flutter has changed, no portlet is loaded: unsaved input would be lost without a word.

One that blocks the drawing thread does keep the app from closing, since the portal cannot ask then.

## Trust

`signature.json` in the folder of a portlet holds the public key of the maker and an Ed25519 signature. Signed is the path and the
SHA-256 of every file, and the target of every link. A changed, missing or additional file breaks it, and so does a link that leads
out of the folder. Only `.DS_Store`, which the Finder writes, does not count.

The code is `signature.dart` in `portdeck_api`, for build and portal alike, and `trust.dart` in `portdeck`, which knows the keys.

## Notifications of the operating system

The inbox sends `alert` for an entry with the urgency `high`: once, not at each change. It sends `alertGone` when the entry goes or is
no longer urgent. `Alerts` in the portal checks that the address is one the portlet opens itself, and hands it to the native side. A
press brings the window to the front and goes to the address like any link. When the app ends, all are withdrawn.

## Faults while drawing

`PortalLook` puts a `FaultGuard` around each portlet. It takes the place of Flutter's error widget, and also hears of faults while
laying out or painting, which leave no widget behind. The portal has none around itself, since the menu must not give way to a card.

## Where the systems differ

| | macOS | Linux | Windows |
|---|---|---|---|
| Own code of a portlet | through an internal method of Flutter | through the public interface | through the public interface |
| Start without a view | public | the view waits in a window nobody sees | the engine starts alone, and its first window is kept for good |
| View of the app | stays where it is | moves into a container that can hold others above it | stays where it is |
| Drawing | as Flutter does it | GTK and Flutter take turns on the drawing context | Impeller is off |
| Closing the window | the native side turns it into the end of the app | Flutter asks the portal | Flutter asks the portal, and the native side asks if there is a second window |

The comments in `PortdeckPlugin.mm`, `portdeck_plugin.cc`, `portdeck_plugin.cpp` and the three `portlet_shell` files give the reason for
each step. Read them before you take one out.
