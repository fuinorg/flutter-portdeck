---
name: fuin-github-actions
description: Rules for GitHub Actions workflows - actions pinned by commit, least permissions, secrets, untrusted input from pull requests, time limits, caches and reading a failed run. Use before changing anything in .github or when a run on GitHub failed.
---

# fuin-github-actions

A workflow that does not meet these rules yet is reported, and changed only when the task covers it.

## Security

- **Every action is pinned by its full commit, with the version beside it** (`uses: owner/name@<sha> # v1.2.3`), since a
  tag can be moved. Dependabot moves the pins where `.github/dependabot.yml` sets it up, and a person merges them; where it
  is missing, propose it together with the pins.
- **A workflow starts with `permissions: contents: read`**, and a job that needs more gets exactly that, on the job.
- **Text a stranger can write never stands in a `run:` line as `${{ ... }}`**: the title, the branch name or the body of a
  pull request goes through `env:` and is used as a quoted variable.
- **`pull_request_target` never checks out or runs the code of a pull request.**
- **A secret goes to the one step that needs it, through `env:`**, never to a whole workflow and never into a command
  line or a file that is kept.

## Workflows

- **A job has a `timeout-minutes`.** Without one, a run that hangs goes on for hours.
- **A newer push cancels the older run of the same branch** (`concurrency`), except for a release or a publication.
- **Tools are pinned too**: the JDK's version, the build wrapper, a container image by its digest.
- **The workflow tests with the same command as a developer's machine.** Only publishing is left to the workflow. What is more than a few lines goes into the build or a
  script that can be run locally.
- **Some projects start no build for a push that changes only certain files** (`paths-ignore`). Documentation that belongs
  to a code change still goes with that change.

## Runs

- **After a push, the run is followed to its end**, and its commit is checked to be the one pushed.
- **A failed run is read in the log of the failed step before anything is changed.** Name the step, the error and the
  cause.
- **A run is started again without a change only when its cause is shown to lie outside the code**, such as a server that
  was down. A test that fails now and then is a bug, see `fuin-testing`.
- **A workflow is proven by its run**, never by a test that compares its text.
