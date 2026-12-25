# Portdeck

Portdeck is a Flutter app frame that shows independent parts, called *portlets*, in one window: like a web portal, but for the
desktop. Each portlet is built, signed and updated on its own; the app takes those it trusts and gives them one menu, one look, one
list of notifications and links between them.

![One window: the portal draws the frame and the menu, a portlet draws the page](doc/desktop.svg)

<img src="doc/crazy-chicken.svg" width="350" alt="Crazy chicken - just hatched">

> **Crazy chicken - just hatched.** Interfaces, formats and even the purpose may change any day. Use it only to try
> ideas, never to build on.

| Folder | Content |
|---|---|
| [example/](example/README.md) | an app with two portlets. **Start here** |
| [packages/portdeck_api](packages/portdeck_api) | for portlets: the messages, the description `portlet.json`, and the commands `check`, `build`, `key` and `sign` |
| [packages/portdeck](packages/portdeck) | for apps: the portal and the inbox |
| [test_portal/](test_portal) | runs one portlet alone |
| [doc/](doc/README.md) | how to make an app or a portlet, how it works inside, the decisions, and [what is proven](doc/proven.md) |

If an AI agent builds your app or portlet, copy the skills [portdeck-app](.agents/skills/portdeck-app/SKILL.md) and
[portdeck-portlet](.agents/skills/portdeck-portlet/SKILL.md) into your repository.

## License

Apache 2.0
