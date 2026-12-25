# Decisions

What holds, why, what was not chosen, and what would change the answer.

## Principles

1. The portal knows nothing about the portlets, and the portlets know nothing about the portal's inside or each other.
2. A portlet is delivered on its own. It can be added, updated or removed without a new build of the app.
3. The portal draws the frame and the menu. The area beside the menu belongs to one portlet, which alone decides what it shows.
4. A missing or failing portlet does not take the others with it, as far as that is possible.

## Not part of it

- A marketplace for portlets.
- Pages put together from parts of several portlets, such as a dashboard with tiles.
- Unloading or exchanging a portlet while the app runs.
- Rights and roles: the services behind the portlets decide what a person may do.
- Running portlets in a web page.

## Loading

### Each portlet has a Flutter engine of its own, in the process of the app

- **Why:** two portlets need not agree on the versions of their packages, and one can be exchanged without building the rest.
- **What it costs:** memory, see the table. The language behind a portlet hardly matters: a small backend in Rust added less than half
  a megabyte.
- **Not chosen:** building all portlets into one app. It costs less, but then each update needs a new app. It is still possible for
  [a single portlet](apps.md#build-a-portlet-into-the-app).
- **Accepted risk:** one process means that a crash in a portlet ends the whole app, and one that blocks the drawing thread stops all.
  A process for each portlet would prevent that; it was not tried.
- **What would change it:** a need to run portlets nobody trusts.

| Measured with Flutter 3.47.0 and small portlets | Linux, no graphics card | macOS, Apple silicon | Windows, with graphics card |
|---|---|---|---|
| Memory for each loaded portlet | 105 to 165 MB | 34 to 40 MB | 10 to 14 MB, without that on the graphics card |
| First picture after the first click | 130 to 210 ms | 140 to 165 ms | 130 to 225 ms |

These figures come from a trial before the present code and were not measured again.

### Portdeck uses internal parts of Flutter

- **Why:** Flutter has no public way for several independent apps in one window. On macOS, for example, only an internal method makes
  an engine run a portlet's own code; without it each portlet would show the app itself.
- **What follows:** app and portlets need exactly the same version of Flutter. Each new version has to be checked on all three systems.
- **How it fails:** where a missing part is noticed, no portlet starts, and the reason is shown. The READMEs of the native sides name
  each part and say what is not noticed.
- **What would change it:** a public way in Flutter.

### A loaded portlet stays loaded until the app ends

- **Why:** on Linux unloading does not give the memory back; loading again costs about 90 MB each time. Ending an engine while it
  draws has also ended a whole app there; why was not found. In the present code that happens only once, when the
  app ends, and 160 of 160 such ends with an animation were clean on Linux.
- **What follows:** a new version is used from the next start on. A hidden portlet draws nothing, but keeps its memory. The usual
  `start` is therefore `on-open`.

### Each version lies in a folder of its own

- **Why:** Windows locks the file of a loaded library, so an update could not replace it. And the person can go back.
- **What follows:** old versions stay until somebody deletes them.

### The interface between portal and portlet is C and JSON

- **Why:** it names nothing of Flutter, so both sides can change inside. JSON can be read in the test portal, and lets a side
  ignore what it does not know.
- **Not chosen:** sharing Dart classes at run time. The engines cannot: each has its own memory.

### A portlet must not need the portal or another portlet

- **Why:** otherwise it could not be built, tested or updated alone.
- **How:** `portdeck_api:check` and `build` fail if one of its packages is `portdeck` or brings a `portlet.json`.
- **Limit:** hidden knowledge, such as reading the files of another portlet, is not found.

### A portlet chooses itself how it manages its state

The API prescribes no package for it. It uses plain Dart and Flutter types.

## Pages and menu

### The page lies above all the portal draws

- **Why:** it is a native view of another engine. The portal cannot draw into the same picture.
- **What follows:** the portal hides the page while it shows a dialog, a drawer or its settings.

### A portlet shows one view at a time

- **Why:** a second view of a running engine is public in Flutter on Linux only. One is enough, since settings and help take the
  place of the page.

### The portal draws the menu, portlets describe it

- **Why:** it is there before any portlet is loaded, looks the same for all, and no text in it can pass for something else.
- **The app decides the order** of the main items, since no portlet knows the others.
- **Icons come from one fixed list**, the Material icons that Flutter brings. So the portal can draw them in the right color and size.

### A link is a text, and the portal reads only its first part

- **Why:** a portlet can lead to a page without knowing whose it is, and without a dependency on it.
- **What follows:** nobody checks the rest of the address before the portlet gets it. The portlet says itself that there is no such
  order.

### The portal sends values for the look, not widgets

- **Why:** widgets cannot go from one engine to another. Each portlet makes its own Flutter theme from color, brightness, font and size
  of text.

### The portal, not a portlet, decides whether the app may end

- **Why:** the person sees once, in one place, all that is not saved.
- **A portlet that does not answer is named and can be passed over.** It must not be able to hold the app.
- **Accepted risk:** when the computer shuts down, the system may end the app before anybody answered. On Windows nobody is asked then.

## Working together

### Portlets tell each other what happened by events

- **Why:** neither side has to know the other, and it can be read in `portlet.json` who sends and who listens.
- **The names of the fields are those of [CloudEvents](https://cloudevents.io)**, an open standard for events between systems. `id`,
  `specversion` and `datacontenttype` are left out, since an event stays inside one program. Who sends one on to a server adds them.
- **An event is not kept for a portlet that is not loaded.** It reads its data when it starts, so it misses nothing. For the rest
  there is `wakes`.
- **The portal checks the sender**, so no portlet can speak for another. The inbox relies on that: nobody can take away a
  notification of somebody else.

### No sockets between portlets

- **Why not:** all run in one process, so none is needed. On Windows a [known fault](https://github.com/dart-lang/sdk/issues/65205) with
  Unix sockets can crash the whole computer, and every account of a computer reaches its local network ports.

### The inbox is a portlet like any other

- **Why:** the portal stays free of a subject, and an app can bring an inbox of its own or none.
- **What follows:** a notification is an event. The portal passes it on without understanding it.
- **The text is Markdown without HTML and without pictures**, so it can load nothing from the internet, and nothing in it can look
  like a button. Real buttons stand below the text.
- **Not possible in a notification:** input fields, progress bars that move, and charts. A link leads to a page for them.

### A link to the internet shows its target first

The text of a link can say anything. So the person sees the name of the server by itself, and agrees before the browser opens.

## Security

### There is no sandbox; the app loads only what it trusts

- **Why:** native code in the process of the app can do all the app can.
- **How:** each portlet is signed with a key of its maker, and the app names the keys it trusts.
- **All files are signed, not the library alone**, since the Dart code lies in other files.
- **The signatures of the operating systems are something else.** The build signs for macOS only because macOS loads no code without
  one; that says nothing about the maker.
- **Accepted risk:** a trusted portlet can read what others keep. And `portal.json` with its keys is not signed: whoever can write
  into the folder of the app can add a key.

### If two trusted makers use the same `id`, neither portlet starts

- **Why:** the portal cannot know which one is meant, and the data of one would go to the other.
- **A stranger's portlet does not count**, or it could keep a trusted one from starting.
- **Not checked:** that the maker owns the domain in the `id`.
