# Requirements

![Sketch of the window with its areas: menu, toolbar, page, status line, notifications and the question before leaving](desktop.png)

**Status: draft.** A first version for macOS, Linux and Windows is built; [what it is proven to do](first-version.md).

A requirement says what must be true, never how it is done. How it is done stands beside it in a file ending in `_design.md`.

## Purpose

Portdeck is a Flutter app frame that shows independent parts, called *portlets*, in one window. It works like a web portal, but
for desktop, tablet and phone.

A team builds a portlet for its own subject without knowing the others. On the desktop, each portlet is shipped and updated on
its own. An app takes the portlets it wants and gets one menu, one look, one list of notifications and links between the parts.

## Terms

| Term | Meaning |
|---|---|
| **Portal** | The frame: window, menu, title, navigation, events. Knows no subject |
| **Portlet** | A part with a subject of its own, such as "Orders" or "Machines". May bring many menu items and pages |
| **View** | What a portlet draws in the page area: a page, its settings or its help |
| **Host app** | The small app around the portal. Gives name, icon, colors, start page and the sources it takes portlets from |

## Principles

1. The portal knows nothing about the portlets, and the portlets know nothing about the portal's inside or each other.
2. A portlet is delivered on its own. On the desktop it can be added, updated or removed without a new build of the app.
3. The portal draws the frame and the menu. The area beside the menu belongs to one portlet, which alone decides what it shows.
4. A missing or failing portlet does not take the others with it, as far as that is possible.

## Requirements

| | Requirement | Design | About |
|---|---|---|---|
| R1 | [Portlets and the host app](R01-portlets-and-host-app.md) | [Design](R01-portlets-and-host-app_design.md) | Finding, loading, updating and packaging portlets |
| R2 | [Menu](R02-menu.md) | [Design](R02-menu_design.md) | One menu for all portlets, items that follow the data, changes at run time |
| R3 | [Addresses and navigation](R03-addresses-and-navigation.md) | [Design](R03-addresses-and-navigation_design.md) | Links between portlets, back and forward, unsaved input |
| R4 | [Page area](R04-page-area.md) | [Design](R04-page-area_design.md) | The area beside the menu belongs to one portlet |
| R5 | [Inbox and notifications](R05-inbox-and-notifications.md) | [Design](R05-inbox-and-notifications_design.md) | The inbox: one list for all portlets, itself a portlet that comes with Portdeck |
| R6 | [Working together](R06-working-together.md) | [Design](R06-working-together_design.md) | Shared choices, events, signing in once, using what others offer |
| R7 | [Look and language](R07-look-and-language.md) | [Design](R07-look-and-language_design.md) | Colors, fonts, common parts, translation, accessibility |
| R8 | [Settings and storage](R08-settings-and-storage.md) | [Design](R08-settings-and-storage_design.md) | What each portlet and the portal keep |
| R9 | [Faults](R09-faults.md) | [Design](R09-faults_design.md) | What happens when a portlet fails |
| R10 | [Security](R10-security.md) | [Design](R10-security_design.md) | Trust, signatures, text and secrets |
| R11 | [Platforms](R11-platforms.md) | [Design](R11-platforms_design.md) | Desktop and phones |
| R12 | [Development](R12-development.md) | [Design](R12-development_design.md) | Test portal, example app and API versions |
| R13 | [Toolbar and status line](R13-toolbar-and-status-line.md) | [Design](R13-toolbar-and-status-line_design.md) | Buttons on every page, finding commands, refreshing, state of the portlets |
| R14 | [App definition](R14-app-definition.md) | [Design](R14-app-definition_design.md) | Name, look, start page, order of the menu, buttons |

## Not part of it

- A marketplace for portlets.
- Pages put together from parts of several portlets, such as a dashboard with tiles that a person can move and resize.
- Unloading or exchanging a portlet while the app runs. Changes take effect at the next start.
- Rights and roles: the services behind the portlets decide what a person may do.
- Running portlets in a web page.

## First version

R1, R2, R3, R4, R5 and R14, with R6.6, R6.7, R7.2, R9.1 and R10.1, the example and the test portal, on macOS first. R5.11 is postponed. Services and further
platforms follow.

## Packages

| Package | For | Content |
|---|---|---|
| `portdeck_api` | portlets | the common API, in plain Dart and Flutter types |
| `portdeck` | host apps | the portal, and the inbox |

A portlet chooses itself how it manages its state; the API prescribes no package for it.

## License

Apache 2.0
