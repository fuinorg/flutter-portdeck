# What the first version is proven to do

As of 2026-12-23, on macOS 26.7.3 with Apple silicon and Flutter 3.47.2. A person has looked at the app of the example that day and saw the menu
and its icons, the orders, the link to a machine and the way back, "Set up a machine", the inbox, and the question about input that is not
saved. **Nothing else was looked at, and nobody has gone through the lines below one by one**: how the rest looks and feels is open.

As of 2026-12-25 `check` and `example` pass on Linux too, on x64 with X11 on a screen in memory, and on Windows 11 on x64. No person
has looked at the app there. What was tried by hand below was tried on macOS.

| Kind | Means |
|---|---|
| **App** | the real app did it, with loaded portlets: `check` is [`packages/portdeck/check/check.sh`](../packages/portdeck/check/check.sh), `example` is [`example/check.sh`](../example/check.sh); on Windows they end with `.ps1`. Clicks and keys were made inside the app, not by a hand |
| **Test** | an automated test. Where the native side takes part, it is played by the test |
| **Gap** | not proven, or not done |

## R1 Portlets and the host app

| | Kind | Proof |
|---|---|---|
| R1.1 | App | `check`: an update is a new folder beside the others, nothing else is built. Test: `loader_test`. Tried once by hand, not in a check: the app of the example starts and runs with the folder of one portlet moved away |
| R1.2 | App | `example`: both portlets are built alone. Test: `independence_test` refuses the portal and other portlets |
| R1.3 | App | `check`: one for another Flutter is left out and the reason logged. Test: `page_test`, the settings show the reason |
| R1.4 | App | `example`: one starts with the app, one for an event; `check`: one for its page. Test: for its items in the menu. Gap: buttons and services come later |
| R1.5 | App | `check`: back to the version before, and an update, each after a restart |
| R1.6 | App | `check`: a built-in portlet beside loaded ones. Test: `built_in_test`. Gap: no phone was tried |
| R1.7 | App | `check`: two portlets with two versions of one package |
| R1.8 | Test | `manifest_test`: the `id` is a domain written backwards; `trust_test`: two makers with one `id`. That a maker owns the domain is not checked |

## R2 Menu

| | Kind | Proof |
|---|---|---|
| R2.1, R2.4, R2.5, R2.9, R2.10 | App | `example`: machines in the menu, a new one at once, a mark, "Orders for it" below a machine. Test: `menu_test` |
| R2.2, R2.3, R2.6, R2.7, R2.8, R2.11 | Test | `menu_test` |
| R2.12 | Test | `menu_test`: a faulty menu is logged and not taken |
| R2.13 | Test | `menu_test` of `portdeck_api`: the check refuses an item without a page. An address of another portlet is only a hint there; the app logs it if nobody opens it |

## R3 Addresses and navigation

| | Kind | Proof |
|---|---|---|
| R3.1, R3.4, R3.6 | App | `example`: from an order to its machine by a click, back, and the last page after a restart. Test: `navigation_test` |
| R3.2 | Test | `navigation_test`, `orders_test`. Not enforced: a portlet has to ask with `canOpen` |
| R3.3 | Test | `machines_test`: the place comes into view |
| R3.5 | App | `check`: quitting and the button of the window ask first. Test: `leaving_test` for saving, discarding and staying |
| R3.7 | Gap | a rule for the makers of portlets; nothing checks it |
| R3.8 | Test | `leaving_test`. One that blocks the drawing thread does keep the app from closing, see [R9](R09-faults_design.md) |

## R4 Page area

| | Kind | Proof |
|---|---|---|
| R4.1, R4.2, R4.4 | App | `check`: portlets take turns; text and cursor are there on return. Test: `page_test` |
| R4.3 | Test | `page_test` for the portal, `orders_test` and `machines_test` for the pages of the example |
| R4.5 | Test | `seen_test`: a hidden portlet draws no frames. Not measured in the app |
| R4.6 | Test | `page_test` |

## R5 Inbox and notifications

| | Kind | Proof |
|---|---|---|
| R5.1, R5.6, R5.10 | App | `example`: a notification of a loaded portlet arrives, its button reaches the portlet, which takes it away. Test: `inbox_test` |
| R5.2 | Test | `inbox_test`: an app without it runs. Gap: an inbox of an app's own was not tried |
| R5.3, R5.4, R5.5, R5.7, R5.8, R5.9 | Test | `inbox_test`. Gap: that a browser really opens for a link to the internet |
| R5.11 | App | `check`: one appears, is taken away with its reason and leads to its entry. The press is made by the check, not by a hand; on Linux a stand-in for the desktop shows it. Test: `inbox_test` |

## The others

| | Kind | Proof |
|---|---|---|
| R6.6 | App | `example`: a new machine loads "Orders", which marks its item. Test: `events_test` |
| R6.7 | Test | `events_test` |
| R7.2 | App | `check`: two loaded portlets take a new look, also the hidden one. Gap: the choice is not kept after the app ends |
| R9.1 | Test | `fault_guard_test`. Not tried in the app |
| R10.1 | App | `check`: a newer one of a stranger does not start. Tried once by hand: the example leaves out a portlet that was changed after signing. Test: `signature_test`, `trust_test`. Gap: a person cannot add a key |
| R11.1 | Gap | macOS with Apple silicon, Linux on x64 with X11, and Windows on x64. Not tried: on Linux Wayland, arm64 and a real window manager; on Windows a real mouse and keyboard, a change of the scale, a second screen; the limits of [Linux](../packages/portdeck_api/linux/README.md#limits) and [Windows](../packages/portdeck_api/windows/README.md#limits) name the rest. Giving the app to other people was not tried: app and portlets are signed ad hoc, without a certificate of Apple. A notarized app needs the hardened runtime, and then probably the entitlement `com.apple.security.cs.disable-library-validation` to load portlets; the example has neither. Whether macOS loads a portlet that was downloaded is open too |
| R12.1 | Test | `orders_test` and `machines_test`: each runs in the test portal without the other |
| R12.2 | App | `example` |
| R12.3 | Test | `manifest_test`: a portlet that is too new is named. Gap: there is only one version of the API, so an older portlet in a newer portal cannot be shown yet |
| R14.1 | App | `example`: the title of the window, the icon in the Dock and the version in the settings come from `portal.json`, as do look, pages and sources. Test: `who_test`. Limit: Finder, the menu bar and "About" show what the app was built with, see [the design](R14-app-definition_design.md#name-icon-and-version) |
| R14.2 | Test | `navigation_test` for the first page, `menu_test` for the order. App: `example` for the first page. Gap: buttons are read and checked but not drawn |
| R14.3 | Test | `loader_test`: a portlet the file does not name stands at the end of the menu |
| R14.4 | App | `build.sh` of the example checks `portal.json`. Test: `definition_test` |

Of [R13](R13-toolbar-and-status-line.md) there is a narrow title line with back, forward, help and settings, and nothing else.
