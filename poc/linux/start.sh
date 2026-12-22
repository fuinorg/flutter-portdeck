#!/bin/bash
# Starts the prototype: the small service of the feed module, and the host. Both end with the window.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
d=$(mktemp -d)
export POC_FEED_PORT_FILE=$d/feed.port
./feed-service "$POC_FEED_PORT_FILE" & service=$!
trap 'kill "$service" 2>/dev/null || true; rm -rf "$d"' EXIT
rc=0; ./host/poc_host || rc=$?
exit "$rc"
