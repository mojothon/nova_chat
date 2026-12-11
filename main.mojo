"""Nova Chat — LLM chat application entry point.

Run with::

    pixi run mojo run -I src main.mojo

Then open http://127.0.0.1:8091/health (backend) — the Next.js
frontend in ``frontend/`` talks to this server on port 8091.
"""

from nova_chat.app import build_app


def main() raises:
    var app = build_app()
    print("Nova Chat backend listening on http://127.0.0.1:8091")
    app.run(host="127.0.0.1", port=8091)
