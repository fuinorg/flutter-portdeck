---
name: fuin-testing
description: Rules for tests - what deserves a test, the level it belongs to, seeing it fail first, independence from machine and clock, flaky tests, and what to run and report. Use when writing, running or judging tests.
---

# fuin-testing

## What to test

- **A test guards what can do harm**: data lost or written twice, a secret that leaks, a check that can be passed around,
  a broken contract with a caller, a crash or a hang. There the failure paths are tested too.
- **Before you write a test, name the harm it prevents.** If you cannot, do not write it. A wording, a color or a layout is
  fixed, not guarded.
- **Many unit tests, fewer integration tests, the fewest end-to-end tests.** Logic stands behind small interfaces, so it
  is tested in seconds, and only what no lower level can show goes higher.
- **A defect found high up is reproduced at the lowest level that can show it**, and that test stays.

## When to trust a test

- **A test is trusted only once it was seen to fail for the right reason.** Break the code on purpose, see red, and
  restore it from a copy. A break that does not compile proves nothing.
- **A test checks the observable effect**, not internals and not what the code says about itself.
- **A fixture holds what the real system produces**, never what the code assumes.
- **A test over a set checks that the set is not empty**: no entries pass every check.

## Independence

- **A test depends on nothing outside itself**: not on the machine's settings, the time zone, the language, the clock, the
  order of the tests or a service on the internet.
- **A test waits for a condition with a time limit**, never for a fixed time.
- **A test cleans up what it made**, also when it fails, and stops what it started before its folder is deleted.

## Running

- **While you work, run the tests of what you changed and of what builds on it. Run the whole suite once before the change
  is called ready**, as a step of its own, and read its result.
- **After a failure, rerun what failed and what the fix touches**, then the whole suite once.
- **The result comes from the exit code and the report**, not from searching the output for a word.
- **Nothing in the tree is edited while its build runs.**
- **Say how long a long run will take before you start it**, from a measured time, or say that it is a guess.

## Failures

- **A test is never weakened, skipped or deleted to get a green build.** If the test is wrong, say why and correct it.
- **A flaky test is a bug.** Find what it depends on. Disable it only if the maintainer agrees, with an issue that says
  why.
- **Report which levels ran, with their results, and every skipped test by name**, never just a count.
