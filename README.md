# Portdeck

Portdeck is a Flutter app frame that shows independent parts, called *portlets*, in one window: like a web portal, but for the
desktop. Each portlet is built, signed and updated on its own; the app takes those it trusts and gives them one menu, one look, one
list of notifications and links between them.

**Status:** a first version for macOS on Apple silicon, Linux on x64 with X11, and Windows on x64. A person has used it on macOS
only; on the others an app that clicks and types by itself has checked it. It depends on internal parts of Flutter, so it holds for
the version in [`.fvmrc`](.fvmrc); see what it depends on and its limits on
[macOS](packages/portdeck_api/macos/README.md#what-it-depends-on-in-flutter),
[Linux](packages/portdeck_api/linux/README.md#what-it-depends-on-in-flutter) and
[Windows](packages/portdeck_api/windows/README.md#what-it-depends-on-in-flutter).

| Folder | Content |
|---|---|
| [`example/`](example/README.md) | an app with two portlets. **Start here** |
| [`packages/portdeck_api`](packages/portdeck_api) | for portlets: the messages, the description `portlet.json`, and the commands `check`, `build`, `key` and `sign` |
| [`packages/portdeck`](packages/portdeck) | for apps: the portal and the inbox |
| [`test_portal/`](test_portal) | runs one portlet alone |
| [`requirements/`](requirements/README.md) | what Portdeck must do, its design, and [what the first version is proven to do](requirements/first-version.md) |
| [`poc/`](poc/README.md) | the prototype it began with |

## License

Apache 2.0
