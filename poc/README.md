# Prototype

This small app shows the central idea of Portdeck at work: an app that loads its parts while it runs. Each part, called a *module*
here and a *portlet* in the [requirements](../requirements/README.md), is built on its own and draws its own page. The app only
draws the menu on the left.

![The app with the module Form open and two new tasks reported by the module Tasks](screenshot.png)

It is an experiment, not the start of the finished packages.

## The three modules

| Module | What it shows |
|---|---|
| **Service feed** | a module with a separate small program behind it, which sends new entries every few seconds |
| **Form** | input fields, menus, a long list and a dialog, and what happens when a module fails |
| **Tasks (Rust)** | a module whose backend is written in Rust and runs inside the app |

## Try it

You need [Flutter](https://docs.flutter.dev/get-started/install) with its tools for desktop apps, and
[Rust](https://www.rust-lang.org/tools/install).

**Linux**

```
bash linux/build.sh
bash out/start.sh
```

**Windows** (also needs the Visual Studio Build Tools 2022 with C++)

```
powershell -ExecutionPolicy Bypass -File windows\build.ps1
out\start.cmd
```

**macOS** (a Mac with Apple silicon; also needs Apple's command line tools, not Xcode)

```
bash macos/build.sh
open out/start.command
```

Then:

1. **Open *Form* and type something.** Go to *Service feed* and back: your text is still there.
2. **Stay on *Form* for a few seconds** after you opened *Tasks (Rust)* once. A red number in the menu counts the new tasks.
3. **Press *Work 3 s* in *Tasks (Rust)*.** The gear keeps turning, since Rust works beside the window. *Block 3 s* in *Form* stops
   the whole window instead, since it works in the drawing thread.
4. **Exchange a module while the app runs.** Press *Close module* in *Form*, replace the folder `out/modules/form` with
   `out/exchange/form`, press *Find again* and open *Form*. It now says version 2.
5. **Break something.** *Throw*, *Break build* and *Panic* are survived. *exit(7)* and *Crash hard* end the whole app.

## What we learned

- **It works.** Modules built apart from each other run in one window, on Linux, Windows and macOS.
- **The language behind a module does not matter.** The Rust backend is a file of less than half a MB and starts with its module.
- **Each module costs memory**, about 100 MB or more on Linux, since it brings its own Flutter engine; about 40 MB on a Mac.
- **A module should stay loaded.** On Linux, closing one while it is drawing can end the app.
- **On macOS it rests on an internal part of Flutter.** Flutter has no public way there to say whose code a module runs, so a new
  Flutter version can break it.
- **There is no protection between modules.** A hard crash in one ends all.

Events between modules, menus from files, the inbox and signatures are described in the requirements and not part of this prototype.

How it is built inside is described in [AGENTS.md](AGENTS.md).
