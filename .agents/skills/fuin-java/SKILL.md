---
name: fuin-java
description: Rules for Java code and Maven builds - Javadoc, null safety, test names, file handling, the Maven wrapper, modules, pinned versions, snapshots, releases and licenses. Use before changing Java code, a pom.xml or a release, together with fuin-code.
---

# fuin-java

## Java code

- **Every public type and method has brief Javadoc** that says what the caller must know: what it does, what may be null,
  what it throws.
- **Null is part of the contract.** Use the null annotations the project already has, on new code too, and check the
  arguments of public methods.
- **Prefer immutable value objects**, and return an unmodifiable view or a copy of an internal collection.
- **Write for the Java version the project compiles for**, as its `pom.xml` says, not for the JDK installed.
- **An interrupt is never swallowed**: restore it with `Thread.currentThread().interrupt()` or pass it on.
- **A file another program reads is written beside its target and then moved over it** with `ATOMIC_MOVE`, so nobody
  reads half of it.

## Tests

- **A new test method's name reads as a sentence.** In a class or module that already uses `testXxx`, keep that form.
- **An assertion states its reason** where the failure would not explain itself, with AssertJ by `.as(...)`.

## Maven

- **Build with the wrapper**, `./mvnw`, and with the project's own `settings.xml` where there is one
  (`./mvnw -s settings.xml verify`).
- **Look into the parent POM before adding configuration**: a plugin or version managed there is not repeated.
- **Every plugin and dependency has a fixed version**, never a range, `LATEST` or `RELEASE`.
- **A version used more than once is a property**, and a set of artifacts that belong together comes from its BOM.
- **A module depends only on what it uses**, with the narrowest scope, and modules never depend on each other in a
  circle.
- **After a change of dependencies, `./mvnw dependency:tree` is read** for what came along and for two versions of one
  library.

## Snapshots and releases

- **Know what a push publishes before you make or propose it.** Where the workflow deploys from a branch, a push to it
  publishes a snapshot, and a commit with a release version uploads a release. `deploy` is never run locally.
- **A version loses `-SNAPSHOT` only for a release.**
- **While they are developed, fuinorg projects may depend on each other's snapshots.** Do not replace one with an older
  release.
- **A release depends only on releases**, never on a snapshot.
- **Dependencies are released before what uses them.** Name that order when more than one project changes.
- **A release is the maintainer's**: prepare the version, the changelog and the commands, and hand them over.
- **A release counts as published only when the repository shows the exact version.** An uploaded one may still wait for
  the maintainer to publish it.
- **Keep the project's license and the header its files carry.** A new dependency's license must allow the project's own.
