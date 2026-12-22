# Design of R4 Page area

Requirement: [R04-page-area.md](R04-page-area.md). Names of fields, messages and files are proposals.

## In short

The portal gives one portlet the whole area beside the menu. Lists, tabs, a part at the side or an overview with tiles are the
portlet's own matter; the portal does not know of them.

## Kinds of views

| Kind | Where |
|---|---|
| `page` | the page area |
| `settings`, `help` | the page area, reached by the portal's own buttons |

One engine draws all views of a portlet, so they share data and state.

## Messages

| Message | From | Meaning |
|---|---|---|
| `shown`, `hidden` | portal | whether the view is seen; a hidden one draws nothing and keeps its state |

## The page lies above what the portal draws

A menu, a hint or a dialog of the portal that reaches into the page area would stand behind the page. The portal hides the page while
it shows one there.

## One view at a time

A portlet shows only one of its views at a time, so its engine needs no second one. Flutter offers a second view of a running engine
publicly on Linux only; on Windows and macOS it is internal.
