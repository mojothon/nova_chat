#!/usr/bin/env bash
# Start the Nova Chat backend with the OPENAI_* config from ~/.env.
#
# The backend reads OPENAI_BASE_URL / OPENAI_API_KEY / OPENAI_DEFAULT_MODEL
# from the process environment.  A leftover export in the invoking shell
# (e.g. a stale provider proxy) would silently override the intended
# endpoint and surface as an upstream 401 ("Invalid token").  Loading
# the config here keeps the server independent of the calling shell.
#
# Precedence: $NOVA_CHAT_ENV, then ./nova_chat.env, then ~/.env.
set -euo pipefail
cd "$(dirname "$0")"

ENV_FILE="${NOVA_CHAT_ENV:-}"
if [ -z "$ENV_FILE" ] || [ ! -f "$ENV_FILE" ]; then
    if [ -f nova_chat.env ]; then
        ENV_FILE=nova_chat.env
    elif [ -f ~/.env ]; then
        ENV_FILE=~/.env
    fi
fi

if [ -n "$ENV_FILE" ] && [ -f "$ENV_FILE" ]; then
    echo "[start] loading OPENAI_* from $ENV_FILE"
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    set +a
else
    echo "[start] no env file found; using current shell environment" >&2
fi

exec ./nova_chat_bin
