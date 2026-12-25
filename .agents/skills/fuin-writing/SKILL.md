---
name: fuin-writing
description: Rules for READMEs, documentation and recorded decisions - plain language, structure, examples that were run, what a landing page answers, and what must not be published. Use when writing or changing documentation or recording a decision.
---

# fuin-writing

## Every text

- **Write for a reader who does not know the project yet**: short sentences, everyday words, and a term explained or linked
  where it first appears.
- **Structure before prose**: a procedure is a numbered list, choices are a bulleted list, a comparison is a table, and a
  paragraph has about three sentences.
- **State what is true now**: no dates, no "since" or "used to", and nobody named. History belongs in the changelog.
- **Say a thing once and link to it.** Two copies soon say different things.
- **A change of behavior changes its documentation in the same commit.**

## Pages

- **A README answers in this order**: what it is in one plain sentence, what it is good for with an example, how to install
  it, and where the details are.
- **A page is either for users or for developers.** A user page says what to do and what to expect; a developer page says
  how it works inside and why. They link to each other.
- **A section starts with what the reader wants to do**, not with the name of a class.

## Examples

- **Every command and every code example was run**, or says that it was not. The output shown is the real one.
- **Examples use made-up data**: `example.org`, `192.0.2.1`, `Jane Doe`.
- **A version in an example is the newest release that holds what the example shows**, or the snapshot if no release does
  yet.

## Decisions

- **A decision that is hard to undo or surprises a reader is written down**: what holds, why, what was not chosen, and what
  would change the answer.
- **An accepted risk names what can happen and why it is accepted.**

## Before it is published

- **Look for names of private machines, accounts, home paths, internal addresses and secrets**, in pictures too, and take
  them out.
- **Check that every link leads somewhere.**
- **Text and pictures of others are used only if their license allows it**, with the attribution it asks for.
