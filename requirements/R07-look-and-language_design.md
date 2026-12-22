# Design of R7 Look and language

Requirement: [R07-look-and-language.md](R07-look-and-language.md). Names of fields, messages and files are proposals.

## In short

The portal sends values, not widgets. Each portlet makes its own Flutter theme from them.

## Messages

| Message | From | Meaning |
|---|---|---|
| `theme` | portal | colors, fonts and spacing, at the start and at every change |
| `language` | portal | language, formats and time zone, at the start and at every change |
| `focus` | portal | the keyboard enters the view |
| `leave` | portlet | Tab or F6 leads out of the view |

## Packages

| Package | Content | Use |
|---|---|---|
| API package | turns the values into a Flutter theme | needed |
| common parts | cards, tables, status marks, dialogs | recommended |

## Icons

Menu, toolbar and notifications name an icon from one fixed list, the Material icons that Flutter brings. So all portlets use the same
ones, and the portal draws them in the right color and size. A name that is not in the list shows a neutral icon and is logged.

## Translation

`label` in `portlet.json` can be a key of a language file of the portlet.

**Not verified:** moving the focus between portlets, and screen readers across their borders.
