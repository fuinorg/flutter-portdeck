# What is proven, and what is not

| System | State |
|---|---|
| macOS 26.7.3, Apple silicon | `check` and `example` pass. A person looked at the app of the example on 2026-12-23 |
| Linux, x64, X11 | `check` and `example` pass as of 2026-12-25, on a screen in memory without a window manager. No person has looked at the app |
| Windows 11, x64 | `check` and `example` pass as of 2026-12-25. No person has looked at the app |

All with Flutter 3.47.2. The person saw the menu and its icons, the orders, the link to a machine and the way back, "Set up a machine",
the inbox, and the question about unsaved input. **How the rest looks and feels has not been judged by anybody.**

How something was proven:

| Kind | Means |
|---|---|
| **App** | the real app did it, with loaded portlets. `check` is [`packages/portdeck/check/check`](../packages/portdeck/check), `example` is [`example/check`](../example), with `.sh` or `.ps1`. The app clicked and typed by itself; no hand did |
| **Test** | an automated test. It plays the native side itself |
| **By hand** | tried once on macOS, in no check |

## Loading, updating, trust

| What | Proof |
|---|---|
| Portlets are built alone and loaded into a finished app | App: `example` |
| A portlet that uses the portal or another portlet is refused by the check | Test: `independence_test` |
| An update is a new folder; the newest that fits is used; the person can go back | App: `check`, each after a restart |
| A portlet for another Flutter is left out, and the settings say why | App: `check`. Test: `page_test` |
| A library that cannot be loaded fails with the reason, and the rest goes on | App: `check` |
| A portlet starts with the app, for its page, for an event, or for its items in the menu | App: `example`, `check`. Test for the menu: `menu_test` |
| Two portlets use two versions of one package | App: `check` |
| A portlet can be built into the app, beside loaded ones | App: `check`. Test: `built_in_test` |
| A newer portlet of a stranger does not start | App: `check` |
| One that was changed after signing does not start | Test: `signature_test`, `trust_test`. By hand |
| Two trusted makers with one `id`: neither starts | Test: `trust_test` |
| A portlet that needs a newer API is named and not started | Test: `manifest_test` |
| The app runs when a portlet is taken away | By hand |

## The app

| What | Proof |
|---|---|
| Name, icon, version, first page and sources come from `portal.json` | App: `example`. Test: `who_test` |
| The look comes from `portal.json` | Test: `portal_theme_test` |
| Mistakes in `portal.json` are found by its check, which the build of the example runs | Test: `definition_test` |
| The app decides the order of the menu and the lines; a portlet it does not name stands at the end | Test: `definition_test`, `menu_test` |

## Menu

| What | Proof |
|---|---|
| Items follow the data of a portlet, a new one shows at once, and marks and numbers change | App: `example`. Test: `menu_test` |
| An item stands below one of another portlet | App: `example`. Test: `menu_test` |
| The menu is there before a portlet runs; open items, selection and place stay; reading and errors are shown in words | Test: `menu_test` |
| If the item of the page goes away, the person is led to the nearest above | Test: `menu_test` |
| A faulty new menu is logged and not taken | Test: `menu_test` |
| An item without a page is refused by the check of the portlet | Test: `menu_test` of `portdeck_api` |

## Pages and links

| What | Proof |
|---|---|
| A link leads to a page of another portlet and back; the last page is there after a restart | App: `example`. Test: `navigation_test` |
| A link nobody opens is not offered, if the portlet asks | Test: `navigation_test`, `orders_test` |
| A link brings a place on the page into view | Test: `machines_test` |
| Portlets take turns in the area, and text and cursor are there on return | App: `check`. Test: `page_test` |
| Keys stay on the side that has the keyboard | App: `check` |
| Pages work at a width of 390 points | Test: `page_test`, `orders_test`, `machines_test` |
| A hidden portlet draws no pictures | Test: `seen_test`. Not measured in the app |
| Help and settings are at the same place for all | Test: `page_test` |
| Quitting and the button of the window ask about unsaved input | App: `check` |
| Saving, discarding, staying, and a portlet that does not answer | Test: `leaving_test` |

## Events and notifications

| What | Proof |
|---|---|
| An event loads a portlet that does not run, which reacts | App: `example`. Test: `events_test` |
| A portlet gets only what it listens to | Test: `events_test` |
| A notification arrives, its button reaches the portlet, and the portlet takes it away | App: `example`. Test: `inbox_test` |
| Order, folding, sections, links and changes in the inbox | Test: `inbox_test` |
| An app without the inbox runs | Test: `inbox_test` |
| An urgent notification appears in the operating system, goes with its reason, and a press leads to its entry | App: `check`. The check makes the press, and on Linux a stand-in for the desktop shows the notification. Test: `inbox_test` |

## Look and faults

| What | Proof |
|---|---|
| Two loaded portlets take a new look, also the hidden one | App: `check` |
| A fault while drawing stays in its portlet, which can be loaded again | Test: `fault_guard_test`. Not tried in the app |

## Developing

| What | Proof |
|---|---|
| Each portlet of the example runs in the test portal without the other | Test: `orders_test`, `machines_test` |

## Not proven

**Systems**

- Linux: Wayland, arm64, a real window manager, and the notifications of a real desktop.
- Windows: a real mouse and keyboard, a change of the scale, and a second screen.
- Phones: none was tried, not even with built-in portlets. Macs with an Intel processor are not supported.
- The rest stands in the limits of [macOS](../packages/portdeck_api/macos/README.md#limits),
  [Linux](../packages/portdeck_api/linux/README.md#limits) and [Windows](../packages/portdeck_api/windows/README.md#limits).

**Giving an app to other people**

- App and portlets of the example are signed for macOS without a certificate of Apple. See
  [what is open there](apps.md#give-the-app-to-others).

**In the app**

- That a browser really opens for a link to the internet.
- An inbox of an app's own.
- An older portlet in a newer portal: there is only one version of the API so far.
- A screen reader, and moving by keyboard from the menu into a page and back. The portal does nothing yet when Tab leads out of a page.
- That following a link changes no data: a rule for the makers of portlets, which nothing checks.
- That a maker owns the domain in the `id` of a portlet.
