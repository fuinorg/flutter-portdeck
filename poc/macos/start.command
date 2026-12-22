#!/bin/bash
# Starts the prototype: the small service of the feed module, and the host. Both end with the window.
# A double click in the Finder opens it in the Terminal.
set -euo pipefail
cd "$(dirname "$0")"
d=$(mktemp -d)
export POC_FEED_PORT_FILE=$d/feed.port POC_MODULES=${POC_MODULES:-$PWD/modules}
./feed-service "$POC_FEED_PORT_FILE" & service=$!
trap 'kill "$service" 2>/dev/null || true; rm -rf "$d"' EXIT
rc=0; "${POC_HOST:-./host.app}/Contents/MacOS/poc_host" || rc=$?
exit "$rc"
