#!/usr/bin/env bash
# Publish nova_chat to the prefix.dev mojo-force channel.
# Requires PREFIX_API_KEY in the environment.
set -euo pipefail
cd "$(dirname "$0")/.."

CHANNEL="mojo-force"
# sort -V:字符串排序会让 0.9.0 赢过 0.10.0,必须按版本号挑最高版本。
PKG="$(find output -name '*.conda' | sort -V | tail -1)"
if [ -z "$PKG" ]; then
  echo "no package found under output/; run: pixi run build" >&2
  exit 1
fi

echo "uploading: $PKG -> $CHANNEL"
rattler-build upload prefix --channel "$CHANNEL" "$PKG"
echo "done"
