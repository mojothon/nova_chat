#!/usr/bin/env python3
"""OpenAI-compatible proxy that disables reasoning for Qwen3-style models.

vLLM exposes ``chat_template_kwargs`` on ``/v1/chat/completions`` to turn off
thinking, but Nova 5.0.2's ``OpenAICompatProvider`` only emits the standard
fields (model / messages / temperature / max_tokens / tools /
response_format).  This proxy sits between nova_chat and a real vLLM server,
injects ``chat_template_kwargs={"enable_thinking": false}`` and forwards the
response — including SSE streams — unchanged.

Usage:
    VLLM_UPSTREAM=http://10.107.6.50:8889/v1 \
    VLLM_API_KEY=... \
    python3 scripts/vllm_no_thinking_proxy.py --port 8890

    OPENAI_BASE_URL=http://127.0.0.1:8890/v1 \
    OPENAI_DEFAULT_MODEL=/app/public_models/Qwen3.6-27B \
    OPENAI_API_KEY=... \
    ./nova_chat_bin
"""

import argparse
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.request import Request, urlopen


UPSTREAM = os.environ.get("VLLM_UPSTREAM", "http://127.0.0.1:8889/v1").rstrip("/")
API_KEY = os.environ.get("VLLM_API_KEY", "")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def _forward(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length) if length else b""
        if not raw:
            self.send_error(400, "empty request body")
            return

        try:
            payload = json.loads(raw)
        except json.JSONDecodeError:
            self.send_error(400, "invalid JSON body")
            return

        # The only behaviour this proxy adds.  Respect an explicit caller
        # setting, otherwise turn off thinking for clean, answer-only SSE.
        kwargs = payload.get("chat_template_kwargs")
        if not isinstance(kwargs, dict):
            kwargs = {}
        kwargs.setdefault("enable_thinking", False)
        payload["chat_template_kwargs"] = kwargs

        headers = {"Content-Type": "application/json"}
        if API_KEY:
            headers["Authorization"] = f"Bearer {API_KEY}"
        path = self.path
        if UPSTREAM.endswith("/v1") and path.startswith("/v1/"):
            path = path[3:]
        upstream = Request(
            f"{UPSTREAM}{path}",
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        try:
            resp = urlopen(upstream, timeout=300)
        except Exception as exc:  # surfaced to nova_chat as a 502-style error
            body = json.dumps({"error": f"upstream error: {exc}"}).encode()
            self.send_response(502)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        self.send_response(resp.status)
        content_type = resp.headers.get("Content-Type", "application/json")
        self.send_header("Content-Type", content_type)
        # Stream SSE line by line so the browser sees real incremental deltas.
        if "text/event-stream" in content_type:
            self.send_header("Cache-Control", "no-cache")
            self.end_headers()
            try:
                for line in resp:
                    self.wfile.write(line)
                    self.wfile.flush()
                    if line.strip() == b"data: [DONE]":
                        break
            except (BrokenPipeError, ConnectionResetError):
                pass
            # The upstream keeps the chunked connection open after [DONE];
            # close ours so the browser's ReadableStream reaches `done`.
            self.close_connection = True
        else:
            body = resp.read()
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        resp.close()

    def do_POST(self):
        self._forward()

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8890)
    parser.add_argument("--host", default="127.0.0.1")
    args = parser.parse_args()
    print(f"vLLM no-thinking proxy: {args.host}:{args.port} -> {UPSTREAM}")
    ThreadingHTTPServer((args.host, args.port), Handler).serve_forever()
