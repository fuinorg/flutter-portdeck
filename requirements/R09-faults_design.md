# Design of R9 Faults

Requirement: [R09-faults.md](R09-faults.md). Names of fields, messages and files are proposals.

## In short

| Fault in a portlet | What happens |
|---|---|
| error while drawing | only that view shows a card with "Load again" |
| crash while it starts | the next start leaves the portlet out and says so |
| blocks the drawing thread | the portal logs its name and how long |
| hard crash or exit | the whole app ends |
| endless loop | the whole app stands still |

## Finding a bad start

The portal notes which portlet it is starting, and clears the note afterwards. If the note is still there at the next start, that
portlet is left out.

## Limit

One process cannot prevent the last two. Work that must not be lost therefore belongs into a service outside the app.
