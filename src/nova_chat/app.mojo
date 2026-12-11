"""Nova app assembly for the Nova Chat backend.

``build_app()`` returns a fully wired :class:`Nova` instance that both
``main.mojo`` (real server) and the TestClient suite reuse.  The app:

- enables permissive CORS (the Next.js frontend runs on a different
  origin in development, e.g. ``http://localhost:3000``);
- registers the chat routes under ``/api``;
- derives and caches the OpenAPI 3.0 spec from the route table
  (served at ``/openapi.json`` + Swagger UI at ``/docs``).
"""

from std.collections import Optional

from nova import Nova, NovaRequest, Response
from nova.http.responses import json, html
from nova.middlewares.cors import CORSMiddleware
from nova.openapi import emit_openapi_from_router, swagger_ui_html

from nova_chat.handlers import (
    health,
    models,
    chat_json,
    chat_stream,
    api_openapi,
    api_docs,
    _set_openapi_spec,
)
from nova_chat.version import __version__


def build_app() raises -> Nova:
    """Build the Nova app with the chat routes registered."""
    var app = Nova()

    # The Next.js frontend calls this backend cross-origin in dev.
    var cors = CORSMiddleware.permissive()
    app.add_middleware(cors.install())

    # Liveness + model catalog
    app.get("/health", health)
    app.get("/api/models", models)

    # Chat: one-shot JSON and SSE streaming
    app.post("/api/chat", chat_json)
    app.post("/api/chat/stream", chat_stream)

    # Generate the OpenAPI spec from the API routes and cache it.
    var router = app.router.take()
    var spec = emit_openapi_from_router(
        router,
        "Nova Chat API",
        __version__,
        "LLM chat backend: Nova (Mojo) serves OpenAI-compatible chat "
        "completions to a Next.js frontend.",
    )
    _set_openapi_spec(spec)
    app.router = Optional(router^)

    # API docs
    app.get("/openapi.json", api_openapi)
    app.get("/docs", api_docs)

    return app^
