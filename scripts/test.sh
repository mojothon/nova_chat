#!/usr/bin/env bash
# Build and run the in-process TestClient suite (echo mode, no LLM or network).
set -euo pipefail
cd "$(dirname "$0")/.."

ENV=.pixi/envs/default
if [ ! -x "$ENV/bin/mojo" ]; then
  echo "mojo not found under $ENV/bin — run 'pixi install' first" >&2
  exit 1
fi

export PATH="$(pwd)/$ENV/bin:$PATH"
export MODULAR_HOME="$(pwd)/$ENV/share/max"
export LD_LIBRARY_PATH="$(pwd)/$ENV/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export NOVA_CHAT_ECHO=1

rm -f nova_chat.mojoc
mojo precompile src/nova_chat -o nova_chat.mojoc

# Never let a stale /tmp binary turn a compile failure into a false pass.
rm -f /tmp/nova_chat_test
mojo build -I src tests/test_chat.mojo -o /tmp/nova_chat_test \
  -Xlinker -L"$(pwd)/$ENV/lib" -Xlinker -lpython3.14
/tmp/nova_chat_test
