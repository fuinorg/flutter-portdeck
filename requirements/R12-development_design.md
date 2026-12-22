# Design of R12 Development

Requirement: [R12-development.md](R12-development.md). Names of fields, messages and files are proposals.

## Test portal

A small app for one portlet alone. It has a menu and a button for each message the portal can send, and logs what the portlet answers.

## Versions of the API

| Case | What happens |
|---|---|
| one side sends a message the other does not know | it is ignored and logged |
| a change breaks older portlets | the version number goes up |
| a portlet is too new for the portal | it is not started, with the reason |
