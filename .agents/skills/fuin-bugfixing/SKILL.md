---
name: fuin-bugfixing
description: How to fix a bug fast and for good - reproduce it on the real case, find the cause from evidence, make the smallest fix with one test that failed before it, and prove it on the same case. Use when a bug is reported or work on a bug issue starts.
---

# fuin-bugfixing

A bug is proven fixed before anything else is built for it.

1. **Reproduce the bug on the real case first**: the same input, version and settings it was seen with. The result is an
   observed output or a measured figure, never a guess. If the real case is out of reach, say so and name what is
   missing.
2. **Take the cause from evidence.** Read the logs and the stack trace of the run that showed the bug, then compare the
   last version that worked with the current one. Name the cause with file and line.
3. **Write one small test that fails because of the bug**, at the lowest level that can show it, and see it fail.
4. **Make the smallest fix that turns it green.** No refactoring and no second improvement in the same change.
5. **Prove the fix with the run of step 1, now on the changed code**, with the same input and settings. If the bug still
   shows, the cause is not understood yet: go back to step 2 instead of adding to the fix. If the real case was out of
   reach, say that only the test proves the fix.
6. **Only then finish as usual**: the whole test suite, the changelog, the review.

## While you search

- **Change one thing at a time**, and undo what did not help before you try the next.
- **"It is not the cause" needs a counter-test too**, just like "it is the cause".
- **Look for the same fault elsewhere** once the cause is known. Report what you find; fix it only if the task covers it.
- **Without a cause or a measurement after a reasonable time, say what is missing** instead of analyzing on.
