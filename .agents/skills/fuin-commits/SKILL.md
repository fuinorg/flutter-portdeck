---
name: fuin-commits
description: Rules for Git - staging, commit messages, trailers, changelog entries, amending and rebasing, and pushing. Use before any git commit, amend, rebase or push.
---

# fuin-commits

## Before a commit

- **`git status` is read first, and only your own files are added**, by name, never with `git add -A` or `git add .`.
- **The tests of the change are green before the commit**, run as a step of their own.
- **One commit holds one change.** Steps on the way are squashed into it before it is pushed.
- **No secret and no file of one machine is committed**: IDE settings, logs, build output, a home path. `git show --stat`
  is read after the commit.

## The message

- **One line of at most 72 characters says in words what changed**, for a reader who does not know the task.
- **The reason goes where it is found later**: a comment, a documented decision or the issue. Where the project uses a
  longer message, follow the project.
- **An agent names its help in a trailer, `Assisted-by: <tool>, <model>`**, below one blank line. It never writes
  `Signed-off-by:` or `Co-Authored-By:`, even when its tool suggests one: the person who pushes vouches for the commit.
- **An issue is closed by a person**, so `Fixes`, `Closes` and `Resolves` are used only when asked for.

## The changelog

- **A change that users notice gets its entry in the same commit**, in the form the project's `CHANGELOG.md` already has. A
  change to the build or to tests alone gets none.
- **An entry says what is different for the user**, and what they must do if something broke.

## Rewriting

- **Amend, squash or rebase only commits that were never pushed.** Fetch first, then check that no branch and no tag of the
  remote holds the commit; no output from the last two means that it was not pushed:

  ```bash
  git fetch origin --tags
  git branch -r --contains <commit>
  git tag --contains <commit>
  ```

- **A pushed commit is repaired by a new commit**, never by a force push. A force push is the maintainer's decision, each
  time.
- **A branch whose commits were never pushed is brought up to date by rebasing it**, and the whole suite runs again. For a
  pushed branch, ask the maintainer first, because a rebase needs a force push.
- **Work of others is never thrown away**: no `git reset --hard`, `git checkout -- <file>` or `git clean` over changes you
  did not make.

## Pushing

- **A push is a fast-forward.** Look first at what it starts: a build, or a publication, see `fuin-java`.
- **After a push, look at the remote's commit and follow the build to its end**, see `fuin-github-actions`.
- **A release tag is created by the maintainer and never moved.** A new release is a new tag.
