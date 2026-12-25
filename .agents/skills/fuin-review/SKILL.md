---
name: fuin-review
description: How a change is read before it is called ready - your own reading of the diff, a second reading by another model, handling findings, and reading the plan of a large change first. Use before calling a change ready and before building a large or security-relevant one.
---

# fuin-review

## Before building

- **The plan of a large change, or of one that touches security, a public API or stored data, is read before it is built.**
  The question is what the plan leaves open: a caller it forgot, an input it does not expect, a step that fails halfway.

## Before calling it ready

1. **Read your own diff from start to end**, as if somebody else had written it. Take out what the task did not order:
   leftover debug output, a changed format, an extra function.
2. **Read it against the skills that apply**, such as `fuin-java` and `fuin-testing`.
3. **Let another model read it**, one that did not write it, where one is available. Give it the task and the diff, not your
   opinion of them, and let it only read. If none is available, say so.
4. **Check every finding yourself** in the named file and line. A finding made up by a model sounds as sure as a true one.
5. **Fix what is right, with a test that failed first where it can do harm.** Decline the rest with a reason.

One such reading is enough. Its fixes are tested, not read again, unless they change the design.

## What a finding is

- **A finding names the file and line, what goes wrong and with which input.** Without that it is a guess.
- **Order by harm**: data loss and security first, then wrong results, then a missing test, then style. What the formatter
  or the compiler checks is no finding.

## The report

- **Say what changed, which tests ran with which result, who read it, which findings were declined and why, and what is not
  done.**
