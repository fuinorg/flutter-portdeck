# Making an app

For whoever makes an app that takes portlets. The few lines of Dart it needs, and a first `portal.json`, are in the
[README of portdeck](../packages/portdeck/README.md#the-app); [example/host/](../example/host) is a whole app.

- [Describe the app](#describe-the-app)
- [Arrange the menu](#arrange-the-menu)
- [Choose the look](#choose-the-look)
- [Say whom you trust](#say-whom-you-trust)
- [Update a portlet, and go back](#update-a-portlet-and-go-back)
- [Build a portlet into the app](#build-a-portlet-into-the-app)
- [What the app keeps](#what-the-app-keeps)
- [What your runner has to do](#what-your-runner-has-to-do)
- [Give the app to others](#give-the-app-to-others)
- [When something is missing](#when-something-is-missing)

## Describe the app

The file `portal.json` says who the app is and what it is made of. All paths in it start at its own folder,
the `base` you name when you open the portal. **The build of Flutter does not copy it**, nor the keys and the portlets: put them there
afterwards. `home` in [the example](../example/host/lib/main.dart) finds that folder from where the program lies.

| Field | Needed | Meaning |
|---|---|---|
| `id` | yes | a domain of yours written backwards, and a name: `org.example.workshop` |
| `name` | yes | the title of the window |
| `version` | yes | three numbers; the settings show it |
| `icon` | no | a picture for the Dock, the window or the taskbar while the app runs |
| `start` | no | the address of the first page; without it, the first page of the menu |
| `portlets` | no | `folders` to look for portlets in, and `trustedKeys`, see [below](#say-whom-you-trust) |
| `theme` | no | see [Choose the look](#choose-the-look) |
| `menu` | no | see [Arrange the menu](#arrange-the-menu) |
| `openWith` | no | which portlet opens a kind of address that several open: `{ "machine": "org.example.machines" }`. Without it the first in the menu does, and the log says so |

`dart run portdeck:check portal.json` finds mistakes and tells them in words; run it in your build. It does not look at the portlets,
so a wrong `id` in `menu` or a wrong `start` shows only in the running app. It also takes `toolbar`,
`belowMenu` and `context`, but **these do nothing yet**.

At its next start the app opens the last page again instead of `start`.

## Arrange the menu

`menu` lists the `id`s of the portlets from top to bottom. `---` is a line.

```json
"menu": ["org.example.orders", "org.example.machines", "---", "org.fuin.portdeck.inbox"]
```

- A portlet you do not name stands at the end. So one that is added later shows up without a change of the file.
- A name without such a portlet is skipped, and so is a line that would separate nothing.
- What stands inside an item is up to its portlet.

The menu is 280 points wide. If less than 390 points are left beside it, it moves into a drawer.

## Choose the look

| Field of `theme` | Meaning | Without it |
|---|---|---|
| `color` | the color all others are made from, such as `#006a6a` | `#006a6a` |
| `font` | the name of a font of the system | the usual one |
| `textSize` | from 0.5 to 3; 1 is usual. It comes on top of the size the person set for the whole system | 1 |
| `brightness` | `light`, `dark` or `system` | `system` |

All portlets take the look at once, also hidden ones. In the settings, behind the button at the upper right, a person can change
the brightness and the size of text. **That lasts until the app ends.**

## Say whom you trust

**A portlet has all rights of the person who runs the app.** It can read and delete their files. So the app starts only portlets that
are signed with a key you trust and that nobody changed afterwards.

1. Get the public key of the maker, a file that ends with `.pub`, in a way you trust.
2. Put it beside `portal.json` and name it under `trustedKeys`.
3. Put the portlet into one of the `folders`, at `<id>/<version>`.

- Without a key no portlet starts, except those [built into the app](#build-a-portlet-into-the-app).
- If two trusted makers use the same `id`, neither of the portlets starts.
- Only you can add a key; a person who uses the app has no button for it.
- **`portal.json` and the keys are not signed.** Whoever can write into their folder can add a key of their own.

How a maker gets a key stands under [Signing](../packages/portdeck_api/macos/README.md#signing).

## Update a portlet, and go back

Each version of a portlet lies in a folder of its own:

```
portlets/
  org.example.orders/
    1.0.0/
    1.1.0/
```

- **Update:** put the new folder beside the old one. The app looks for portlets when it starts, and takes the newest version that
  fits and is trusted.
- **Go back:** in the settings, press *Go back to version …*. The next start uses the version before. A version newer than the
  one the person left is used again as soon as there is one.
- **Remove:** delete the folder while the app does not run. The data of the portlet stay, see
  [What the app keeps](#what-the-app-keeps).

The portal never deletes a version. Keep at least one older one, or there is nothing to go back to.

A portlet fits only if it was built with **exactly the version of Flutter** the app was built with. So when you raise Flutter, all
portlets have to be built again.

## Build a portlet into the app

A portlet can also be an ordinary package your app depends on. Its code is the same.

1. Add the package to `pubspec.yaml`. It has to name `portlet.json` under `assets` in its own.
2. Hand it over when you open the portal:
   ```dart
   final orders = await BuiltInPortlet.fromAsset('packages/portdeck_example_orders/portlet.json', startOrders);
   final core = await PortalCore.open(app: app, base: base, data: data, builtIn: [orders, inbox]);
   ```

This example was not run as it stands here; [try.sh](../example/try.sh) loads the portlet in the same way. `BuiltInPortlet` comes
from `package:portdeck_api/portlet.dart`.

| | Loaded | Built in |
|---|---|---|
| Update | without the app | with the app |
| Signature | needed | not needed |
| Packages | each portlet has its own versions | all agree on one version |
| Runs in a debug build | no | yes |

The [inbox](portlets.md#tell-the-person-something) is built in. Leave it out, and notifications reach nobody; the portlets need no
change.

## What the app keeps

You name the folder for data when you open the portal.

| Path in it | Content |
|---|---|
| `portal/last_page` | the address of the page shown last |
| `portal/skipped_versions.json` | the versions the person went back from |
| `portlets/<id>/` | what the portlet with this `id` keeps; the portal never reads it and never deletes it |

It keeps nothing else there: not the size of the window, not which items of the menu are open, and not the look. On Windows
notifications also leave a [key in the registry](../packages/portdeck_api/windows/README.md#limits).

## What your runner has to do

The runner is the native part Flutter makes for an app in `macos/`, `linux/` and `windows/`. It also sets the size of the window.

| System | What it needs |
|---|---|
| macOS | The app must not run in Apple's sandbox, which keeps it from loading portlets. If your window or your app has a delegate of its own, see below |
| Linux | The runner as Flutter makes it |
| Windows | [Two lines](../packages/portdeck_api/windows/README.md#the-app) |

**macOS, a delegate of your own:** the portal asks about unsaved input before the app ends, and needs to hear of it.

- A window delegate has to call `terminate:` in `windowShouldClose:` and return `NO`.
- An app delegate should be a `FlutterAppDelegate`. Without it nobody is asked about unsaved input; the log says so.

**Name and icon:** `portal.json` sets them while the app runs. What the system shows before that comes from the runner, so set it
there too: the icon and name in Finder, the menu bar and "About" on macOS, the icon of the program file on Windows, and the file
that starts the app on a Linux desktop.

## Give the app to others

- **Portlets run only in a release build.** In a debug build all loaded ones are left out, and the settings say so.
- **`uses-material-design: true`** has to stand in the `pubspec.yaml` of the app, or its icons are boxes.
- **macOS, for people outside your team:** not tried. An app that Apple notarizes needs the hardened runtime, and then probably the
  entitlement `com.apple.security.cs.disable-library-validation` to load portlets. Whether macOS loads a portlet that was
  downloaded is open too.
- **Notifications of the operating system** have limits of their own on
  [macOS](../packages/portdeck_api/macos/README.md#limits), [Linux](../packages/portdeck_api/linux/README.md#limits) and
  [Windows](../packages/portdeck_api/windows/README.md#limits).

## When something is missing

| You see | Look at |
|---|---|
| a portlet is not in the menu | the settings: each one that is left out stands there with the reason |
| "… cannot be shown" in place of a page | the reason stands behind it. A portlet has 15 seconds to answer after it was loaded |
| an item or a link leads nowhere | the log: at the start it names links nobody opens |

The portal writes its log with `debugPrint`. Give `PortalCore.open` a `log` of your own to keep it in a file.
