# Design of R10 Security

Requirement: [R10-security.md](R10-security.md). Names of fields, messages and files are proposals.

## In short

There is no sandbox: all portlets share one process and have all rights of the person. The protection is to load only what is trusted.

## Signature

1. The file `signature.json` in the folder of a portlet holds the key of its maker and a signature (Ed25519) over all other files:
   on macOS the code lies in `App.framework` and not in the library alone. A changed, missing or additional file breaks it.
2. The portal checks it before it loads the library.
3. It accepts the keys the host app brings and those the person added.

## Text

Text in the menu and the toolbar is drawn as plain text. The text of a notification is Markdown without HTML and without pictures from
the internet, see [R5](R05-inbox-and-notifications_design.md#markdown).

## Secrets

A service returns the result, such as an open connection, never the secret behind it.
