# Design of R8 Settings and storage

Requirement: [R08-settings-and-storage.md](R08-settings-and-storage.md). Names of fields, messages and files are proposals.

## In short

| Who | Keeps | Where |
|---|---|---|
| portlet | its settings and data | a folder of its own, named after its `id` and told to it by `create`; the portal never reads what is in it |
| portal | window size, opened menu items by `id`, the last address | a file of its own |

## Limit

The border is an agreement, not a lock: all portlets run with the rights of the same person, see [R10](R10-security_design.md).
