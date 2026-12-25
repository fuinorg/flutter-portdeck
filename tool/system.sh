# All that differs between macOS and Linux for the scripts of this repository. They source it.
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
case $(uname -s) in
  Darwin)
    system=macos
    library=module.dylib                                 # the native side of a built portlet
    data_home="$HOME/Library/Application Support"        # where apps keep their data
    app_suffix=.app
    built() { echo "$1/build/macos/Build/Products/$2/$3.app"; }      # project Debug|Release name: the app Flutter built
    program() { echo "$1/Contents/MacOS/$2"; }                       # app name: the program in it
    copy() { ditto "$1" "$2"; }                                      # a folder, to a path that does not exist yet
    edit() { sed -i '' "$@"; }                                       # a file in its place
    launch() { open -n "$1"; }                                       # app name
    add_input() { cp "$root/packages/portdeck/check/AppDelegate.swift" "$1/macos/Runner/"; }  # project: lets its app click and type
    checked() { "$@"; }                                              # runs an app that checks itself
    ;;
  Linux)
    system=linux
    library=module.so
    data_home=${XDG_DATA_HOME:-$HOME/.local/share}
    app_suffix=
    case $(uname -m) in x86_64) processor=x64 ;; aarch64) processor=arm64 ;; *) echo "unknown processor $(uname -m)" >&2; exit 1 ;; esac
    built() { echo "$1/build/linux/$processor/$(echo "$2" | tr '[:upper:]' '[:lower:]')/bundle"; }
    program() { echo "$1/$2"; }
    copy() { cp -R "$1" "$2"; }
    edit() { sed -i "$@"; }
    launch() { setsid -f "$(program "$1" "$2")" >/dev/null 2>&1; }
    add_input() { cp "$root/packages/portdeck/check/main.cc" "$1/linux/runner/"; }
    # Its keys do not go through the input method of the person, and its notifications not to their desktop.
    checked() { GTK_IM_MODULE=gtk-im-context-simple dbus-run-session -- "$@"; }
    ;;
  *) echo "The scripts run on macOS and Linux only, not on $(uname -s)." >&2; exit 1 ;;
esac
