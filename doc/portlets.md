# Making a portlet

For whoever makes a portlet. Begin with the [README of portdeck_api](../packages/portdeck_api/README.md): it has a whole small
portlet and the commands that check, build and sign it. The pieces shown here are taken from the two portlets of the
[example](../example/README.md), unless they say otherwise.

- [Describe it](#describe-it)
- [Open pages and follow links](#open-pages-and-follow-links)
- [Put items into the menu](#put-items-into-the-menu)
- [Tell the person something](#tell-the-person-something)
- [Tell other portlets something](#tell-other-portlets-something)
- [Keep unsaved input safe](#keep-unsaved-input-safe)
- [Settings and help](#settings-and-help)
- [Take the look of the app](#take-the-look-of-the-app)
- [Keep data](#keep-data)
- [Bring a backend in another language](#bring-a-backend-in-another-language)
- [Try it alone](#try-it-alone)
- [What happens when it fails](#what-happens-when-it-fails)

## Describe it

`portlet.json` tells the portal all it must know before the portlet runs.

| Field | Needed | Meaning |
|---|---|---|
| `id` | yes | a domain of yours written backwards, and a name: `org.example.orders`. It never changes: data and the place in the menu hang on it |
| `name` | yes | what the person sees |
| `version` | yes | three numbers; the newest that fits is used |
| `api` | yes | the version of the portlet API, now `1` |
| `start` | no | when it is loaded, see below |
| `opens` | no | the kinds of address it opens, see [below](#open-pages-and-follow-links) |
| `menu` | no | see [below](#put-items-into-the-menu) |
| `sends`, `listens` | no | events, see [below](#tell-other-portlets-something) |
| `settings`, `help` | no | `true` if it has a view of that kind |
| `maker`, `license`, `website` | no | who made it; not shown anywhere yet |

The build adds `flutter` and `library`. `actions`, `offers` and `needs` are checked, but **do nothing yet**.

| `start` | The portlet is loaded | For |
|---|---|---|
| `on-open`, the usual one | when a page of it is opened, when an item of the menu needs [its list](#put-items-into-the-menu), or when an event [wakes](#tell-other-portlets-something) it | most portlets, since each loaded one costs memory |
| `with-app` | when the app starts | one that notifies on its own, or shows a number in the menu right away |

Once loaded, a portlet runs until the app ends. While the app is closed, none runs.

## Open pages and follow links

A link is a text, the **address**: `order:4711?section=payments`.

| Part | Example | Who reads it |
|---|---|---|
| kind | `order`, in lower case | the portal, to find the portlet that opens it |
| what to show | `4711` | the portlet |
| place on the page, if any | `section=payments` | the portlet |

Name the kinds you open. `view` is a name for yourself; the portal does not use it.

```json
"opens": [ { "address": "orders", "view": "list" }, { "address": "order", "view": "order" } ]
```

`PortalLink`, which your start function gets, is the way to the portal:

| You want to | Use |
|---|---|
| know what to show now | `portal.shown`: the kind of view, and for a page its address |
| lead the person to a page, yours or another portlet's | `portal.open(address)` |
| know whether anybody opens a kind | `await portal.canOpen('machine')` |
| open a page of the internet | `portal.browse(url)`; the person sees the target first and agrees |
| say what you show | `portal.send(PlaceMessage(address: …, title: …))` |

**Rules**

- **Following a link never changes data.** A link only shows something. Whatever changes data needs a press on a button on the page.
  Nothing checks this; it is up to you.
- **Do not offer a link that leads nowhere.** Ask `canOpen` first and show plain text otherwise. The answer stays the same as long as
  the app runs.
- **Send a `PlaceMessage` each time you show another page**, also when the portal asked for it. The title comes from it, and back,
  forward and the last page after a restart.
- **Only the portlet whose page is shown can lead the person elsewhere.** `open` and `browse` of any other are refused and logged.
- **A page works from a width of 390 points on.** The portal gives you the whole area beside the menu, and never less than that
  unless the window itself is narrower.
- **Your page stays as it was left** while another portlet has the area. Hidden, it draws nothing.

## Put items into the menu

The portal draws the menu, also for a portlet that does not run yet. You describe it: one main item, and what is below it.

```json
"menu": {
  "id": "machines", "label": "Machines", "icon": "precision_manufacturing", "opens": "machines:all", "count": "total",
  "items": [ { "each": "machines", "id": "machine/{machine}", "label": "{name}", "opens": "machine:{machine}" } ]
}
```

| Field | Meaning |
|---|---|
| `id` | the lasting name of the item, unique in the portlet. Selection and open items hang on it |
| `label` | the text |
| `icon` | a name of the [Material icons](https://fonts.google.com/icons). The main item needs one. An unknown one shows a circle |
| `opens` | the address a press opens. The main item needs it; another one may only hold items |
| `items` | the items below it, on as many levels as you like |
| `each` | one item for each entry of the list with this name. Not for the main item |
| `count`, `badge` | the name of a value, shown as a number or as a mark |
| `order` | a whole number for the place among the items below the same one; without it the order of the file |
| `startsOpen` | `true` if it is open at first |
| `parent` | puts the item below one of another portlet, see below |

**Lists.** `{machine}` and `{name}` are values of an entry. Each time the person opens the item above, you get a `ListMessage` with
the name of the list and the values of the items above it. Answer with `ItemsMessage`, and send it unasked whenever the list changes:

```dart
portal.send(ItemsMessage(name: 'machines', entries: [{'machine': 'm7', 'name': 'Build box'}]));
```

This line is shortened from [machines.dart](../example/machines/lib/machines.dart). Send back the `values` you were asked with, or
the entries do not reach their item. With `error` the person reads what went wrong, and the entries there were stay.

With hundreds of entries a menu is of no use. Supply the last used ones, and an item that opens a page with a search.

**Numbers and marks.** `ValueMessage(name: 'total', value: 2)` sets one, a null value takes it away. An entry can bring its own
under the same name.

**Below another portlet's item.** `menu` can be a list: one main item, and items with a `parent`. This one stands below each machine,
whoever shows machines:

```json
{ "id": "for/{machine}", "label": "Orders for it", "icon": "list_alt", "opens": "orders:{machine}", "parent": "machine:{machine}" }
```

If no portlet opens that kind of address, the item stands at the top level, or is left out if it needs a value of the missing one.

**Another menu while you run.** `MenuMessage` replaces the whole menu until the app ends. A faulty one is logged, and the menu stays.

If the item of the shown page goes away, the person is led to the nearest one above it and told why.

## Tell the person something

A notification is an event the inbox shows. `Note` writes it for you:

```dart
portal.send(PublishMessage(
  event: const Note(
    title: 'Build box is hot',
    icon: 'device_thermostat',
    urgency: Urgency.high,
    text: '**82 °C**, more than 70 °C. [Show the temperature](machine:m7?section=temperature)',
    actions: [NoteAction(label: 'Cool it', does: 'cool', icon: 'ac_unit')],
  ).event(source: 'org.example.machines', subject: 'hot-m7'),
));
```

This is shortened from [machines.dart](../example/machines/lib/machines.dart), and needs these lines in `portlet.json`:

```json
"sends": [ "org.fuin.portdeck.notification", "org.fuin.portdeck.notification.gone" ],
"listens": [ { "type": "org.fuin.portdeck.notification.action", "wakes": true } ]
```

| Part | Meaning |
|---|---|
| `title` | the row in the inbox |
| `urgency` | `low`, `normal` or `high`. Urgent ones stand first |
| `text` | shown when the person opens the row |
| `sections` | parts of the text that open and close on their own |
| `actions` | buttons. `does` is what you get back |
| `subject` | your number for it. Send it again with the same number to change it; what the person opened stays open |

- **When the reason is gone**, send `Note.goneEvent` with the same `subject`. The person cannot remove a notification.
- **A press on a button** arrives as an event. `Note.pressed(event, id)` says which button of which notification it was, or null if it
  is for another portlet. The button stays off until you send the notification again or take it away.
- **After a restart the inbox is empty.** Send again what still holds.
- **The text is Markdown**: headings, lists, tables, emphasis, code, links, and icons as `:warning:`. HTML stands there as text, and a
  picture is replaced by its description. A link to an address leads into the app, one to the internet asks first.

**Urgent ones also appear as a notification of the operating system.** You only set `high`. A press on it brings the app to the front
and opens the entry in the inbox. It goes when the reason is gone, when the notification is no longer urgent, or when the app ends.

### An inbox of your own

An app can leave out the inbox and bring a portlet that listens to `org.fuin.portdeck.notification` and
`org.fuin.portdeck.notification.gone`, and sends `org.fuin.portdeck.notification.action`. Its `data` is
`{ "portlet": "<id of the sender>", "does": "<of the button>" }`, its `subject` that of the notification.

It can use the notifications of the operating system as well:

| Message | Fields | Meaning |
|---|---|---|
| `alert` | `name`, `title`, `text`, `address` | show it. One with the same `name` takes its place. A press leads to `address`, of a kind the portlet opens itself |
| `alertGone` | `name` | take it away |

`title` and `text` are plain, without Markdown. Any other portlet should leave these two to the inbox.

## Tell other portlets something

An event says that something happened. The sender does not know who listens, and the listener not who sent it.

```json
"sends": [ "org.example.machine.added" ]
```

```json
"listens": [ { "type": "org.example.machine.added", "wakes": true } ]
```

Send it with `PublishMessage`; it arrives as an `EventMessage` in `portal.onMessage`.

| Field of `Event` | Meaning |
|---|---|
| `type` | what happened; listeners choose by it. It begins with the domain of whoever defined it |
| `source` | your `id` |
| `subject`, `time` | what it is about and when it happened, if that helps |
| `data` | the content, as JSON. The portal does not look into it |

- **The portal refuses an event** whose `type` is not under your `sends` or whose `source` is not you. The log says so.
- **A portlet that is not loaded gets nothing**, and reads its data when it starts. With `wakes` the portal loads it first.
- **There is no answer.** An event is news, not a question.
- **Never put a secret into an event.** Any portlet can listen.
- **Go by `type`, never by `source`**, or you depend on one portlet.
- **Add fields, never change them.** Listeners ignore what they do not know. If a field has to change its meaning, make a new type,
  such as `org.example.machine.added.v2`.

## Keep unsaved input safe

Set `portal.unsaved` to an object that implements `Unsaved`:

| Method | Does |
|---|---|
| `open(reason)` | gives each open entry in words, such as "The note to order 4711 is not saved" |
| `save()` | saves all. If it throws, the app stays and shows the error |
| `discard()` | gives up all |

The portal asks before it shows **another page of your portlet**, and before **the app closes**. It shows what is open in one dialog
with *Save*, *Discard* and *Cancel*. It does not ask when the person goes to another portlet, since your page stays as it is.

**Answer soon.** Saying what is open may take 3 seconds, saving 30. After that the portal names your portlet and offers to go on
without it. A portlet cannot keep the app open.

## Settings and help

With `"help": true` the button **?** above your page shows your help. With `"settings": true` your portlet has a button *Settings* in
the settings of the app. `portal.shown` then has the kind `ViewKind.help` or `ViewKind.settings` and no address.

You have one view at a time: what you draw for help or settings takes the place of the page.

## Take the look of the app

Put `PortalLook` above your `MaterialApp`, as in the [README](../packages/portdeck_api/README.md#a-portlet). It gives you a Flutter
theme from the color, brightness and font of the app, and sets the size of text. It follows every change.

Take colors from the theme and never fix the height of a text, so your page works in dark mode and with large text.
Your `pubspec.yaml` needs `uses-material-design: true`, or your icons are boxes.

## Keep data

`portal.data` is a folder for your portlet alone. It is the same for all versions, so a newer one may meet the files of an older one,
and after going back an older one those of a newer. It is empty if there is no such folder, as in some tests.

The border is an agreement, not a lock: every portlet can read every file of the person.

## Bring a backend in another language

A portlet can open a native library by itself. `--with <file>` of the build puts it beside the portlet, and `portal.folder` says where
that is. The limits of each system tell how to open it, what was tried, and why plugins with native code do not work:
[macOS](../packages/portdeck_api/macos/README.md#limits), [Linux](../packages/portdeck_api/linux/README.md#limits),
[Windows](../packages/portdeck_api/windows/README.md#limits).

What such a library has to observe, learned with one in Rust:

- **Send to Dart through a port**, with `NativeApi.postCObject`, not through a callback. A port that is gone refuses the message; a
  callback into Dart code that is gone crashes the app.
- **Stop its threads with a `NativeFinalizer`, and hold that in a static field.** Dart runs a finalizer at the end of an engine only
  while it can be reached. Otherwise the thread runs on.
- **Let no panic or exception cross into C.** It ends the whole app.
- **Compare your copy of `Dart_CObject` with the Dart SDK** each time Flutter is raised.

## Try it alone

The [test portal](../test_portal/README.md) runs one portlet without an app and without others. It has a button for each message and
shows what the portlet answers. In a widget test, `TestPortal` with a `Session` does the same: `session.send` sends a message, and
`session.record` has all that was said, an event as "heard by nobody here" if the portlet does not listen to it itself. See
[orders_test.dart](../example/orders/test/orders_test.dart).

`dart run portdeck_api:check` finds mistakes in `portlet.json`. It also fails if your package depends on `portdeck` or on another
portlet, directly or not. Add it to your build.

## What happens when it fails

| In your portlet | What happens |
|---|---|
| an error while drawing | a card with *Load again* stands in its place; the menu and the other portlets go on. `FaultGuard` does the same for a part of your page |
| an error in a callback | it is logged, and nothing changes on the screen |
| it cannot start | the page says why, and so do the settings |
| it blocks the drawing thread | **the whole window stands still**, also the menu and the other portlets |
| an endless loop | **the whole app stands still** for good |
| a crash in native code, or `exit()` | **the whole app ends**, without a question about unsaved input |

So long work belongs into an isolate or a thread, and work that must not be lost into a service outside the app.
