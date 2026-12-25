# Documentation of Portdeck

Portdeck is a Flutter app frame, the **portal**, that shows independent parts, called **portlets**, in one window. It works like a
web portal, but for the desktop.

A team builds a portlet for its own subject without knowing the others, and ships and updates it on its own. An app takes the
portlets it wants and gets one menu, one look, one list of notifications and links between the parts.

![The window: the portal draws the menu and the line above the page, a portlet draws the page](desktop.svg)

What has a dashed outline is planned and not there yet: the buttons of the toolbar, the controls below the menu and the status line.
All that is planned stands in the [Portdeck Roadmap](https://github.com/orgs/fuinorg/projects/2).
Today the line with the title stands above the page only, and the menu reaches up to the top.

## Where to read on

| You want to | Read |
|---|---|
| see it at work | [the example](../example/README.md): an app with two portlets |
| make an app that takes portlets | [Making an app](apps.md) |
| make a portlet | [Making a portlet](portlets.md) |
| change Portdeck itself | [How it works inside](inside.md) |
| know why something is as it is | [Decisions](decisions.md) |
| know what you can rely on | [What is proven](proven.md) |

## Terms

| Term | Meaning |
|---|---|
| **Portal** | the frame: window, menu, title, navigation, events. It knows no subject |
| **Portlet** | a part with a subject of its own, such as "Orders" or "Machines" |
| **View** | what a portlet draws beside the menu: a page, its settings or its help |
| **App** | the small app around the portal. It gives the name, the icon, the colors and the first page, and says where its portlets lie and whom it trusts |
| **Address** | the text of a link, such as `order:4711` |
| **Inbox** | the list of the notifications of all portlets. It is a portlet too, and comes with Portdeck |
