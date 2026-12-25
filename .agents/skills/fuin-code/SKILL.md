---
name: fuin-code
description: General rules for code in any language - scope of a change, comments, input from outside, downloads, secrets, error handling, shell scripts and measurements. Use before changing code of any kind.
---

# fuin-code

## A change

- **Read the code around a change first and write in its style**: its names, its structure, its libraries.
- **Never format the whole tree.** Format at most the files you edited, and only with the project's own settings, so the
  change is not buried in the diff.
- **A new dependency is proposed before it is added**, with what it saves and its license.
- **A public API is changed only on purpose.** Name every break of a caller, in the change and in the changelog.

## Comments

- **A comment says why, never what**, in one line where it can. Prefer a small, well-named method over a comment that
  explains a block.
- **Code, comments and test names state the constraint itself**, not an issue number: the reader has the code, not the
  tracker.

## Input and downloads

- **Input from outside is validated before it reaches a file, a command or a decision**: arguments, the environment, a
  file, an answer from another program.
- **A command is run with a list of arguments**, never put together as a string for a shell.
- **A download is checked against the digest its source names before it is used**, has a time limit and a bounded number
  of attempts, and never passes credentials on to another host.
- **A file another program reads is written beside its target and then moved over it in one step**, in Java with
  `ATOMIC_MOVE`, so nobody reads half of it.

## Secrets

- **A secret is stored only encrypted**, and is never handed on to a program or host that does not need it.
- **A test uses a made-up secret** that no scanner and no reader can take for a real one.

## Errors

- **An error ends in a non-zero exit code or an exception that says why.** Never catch one only to go on with less.
- **An error from another service keeps that service's own words**: its status, code and message, with secrets left out.
  "Request failed" alone is a bug.
- **A wrapping exception keeps the original as its cause.**
- **Every call that can wait has a time limit**, and a person can change it where a slow network or machine needs it.

## Shell scripts

- **A script stops at the first failure** (`set -euo pipefail`), and a failure that is expected is handled by name.
- **Variables are quoted.** A path that is deleted is checked to be set and to be the one meant.
- **A script that changes a machine removes only what it created**, also after an interrupt, and names what it left.
- **A process is stopped by its PID**, never by a name pattern, which also hits others.

## Measurements

- **A question about a library or an approach is answered by a small throwaway project**, not by a guess and not inside
  the real code.
