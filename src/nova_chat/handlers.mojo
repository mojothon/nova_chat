"""HTTP handlers for the Nova Chat backend.

Three surfaces are exposed for the (separate) Next.js frontend:

- ``GET  /health``       — liveness probe.
- ``GET  /api/models``   — chat models available from the configured endpoint.
- ``POST /api/chat``     — one-shot chat: JSON in, full JSON reply out.
- ``POST /api/chat/stream`` — streaming chat via Server-Sent Events
  (one ``data:`` frame per content delta), plus ``/openapi.json`` and
  ``/docs`` (Swagger UI) generated from the route table.

Request body (both chat endpoints)::

    {"messages": [{"role": "user", "content": "hello"}],
     "model": "gpt-4o",            # optional, env default when blank
     "temperature": 0.7,           # optional
     "max_tokens": 4096}           # optional

In ``echo`` mode (``NOVA_CHAT_ECHO=1``) the backend answers with the
last user message locally — no network, no API key — which is what the
TestClient suite exercises.
"""

from std.collections import List, Optional
from std.python import Python, PythonObject

from nova import NovaRequest, Response
from nova.http.responses import json, html
from nova.http.sse import SseChannel, SseEvent, stream_sse_response
from nova.openapi import swagger_ui_html

from nova.llm.types import ChatRequest, Message

from nova_chat import llm


# ── Helpers ─────────────────────────────────────────────────────────


def _body_utf8(req: NovaRequest) raises -> String:
    """Decode the raw request body bytes as UTF-8.

    ``NovaRequest.body_text()`` replaces non-ASCII bytes with ``?``,
    which would corrupt Chinese input — decode the raw bytes instead.
    """
    return String(unsafe_from_utf8=Span[UInt8, _](req.body))


def _json_string(s: String) raises -> String:
    """Return *s* as a JSON string literal (quotes included).

    ``ensure_ascii=False`` keeps UTF-8 (e.g. Chinese) as readable text
    in the wire body instead of ``\\uXXXX`` escapes.
    """
    var py_dumps = Python.evaluate(
        "lambda o: __import__('json').dumps(o, ensure_ascii=False)"
    )
    return String(py_dumps(PythonObject(s)))


def _json_load(raw: String) raises -> Optional[PythonObject]:
    """Parse raw JSON; ``None`` on failure."""
    var py_json = Python.import_module("json")
    try:
        return Optional[PythonObject](py_json.loads(PythonObject(raw)))
    except:
        return None


def _get_field(obj: PythonObject, key: String) raises -> Optional[PythonObject]:
    """Fetch ``obj[key]`` without raising (``None`` when missing)."""
    try:
        return Optional[PythonObject](obj[PythonObject(key)])
    except:
        return None


def _is_list(obj: PythonObject) raises -> Bool:
    """True when *obj* is a Python list (not a dict / string / number)."""
    var check = Python.evaluate("lambda x: isinstance(x, list)")
    return Int(py=Python.int(check(obj))) == 1


def _parse_chat_request(req: NovaRequest) raises -> Optional[ChatRequest]:
    """Parse the JSON body into a :class:`ChatRequest`.

    Returns ``None`` on missing/invalid JSON or an empty ``messages``
    array.  ``model`` / ``temperature`` / ``max_tokens`` are optional.
    """
    var raw = _body_utf8(req)
    if raw == "":
        return None

    var obj = _json_load(raw)
    if not obj:
        return None

    # messages: [{role, content}, ...]
    var py_msgs = _get_field(obj.value(), "messages")
    if not py_msgs:
        return None
    var msgs_val = py_msgs.value()
    if not _is_list(msgs_val):
        return None
    var py_len = Python.evaluate("lambda x: len(x)")
    var n = Int(py=py_len(msgs_val))
    if n == 0:
        return None

    # A malformed entry must be a 400, not a 500 with a raw Python KeyError.
    var msgs = List[Message]()
    for i in range(n):
        try:
            var m = msgs_val[PythonObject(i)]
            var role = String(m["role"])
            var content = String(m["content"])
            if role == "" or content == "":
                return None
            msgs.append(Message(role=role, content=content))
        except:
            return None

    # Blank `model` means "use the configured default" — never answer with
    # an empty model name (the old behaviour broke both echo mode and clients
    # that omit the field).
    var model = llm.default_model()
    var model_opt = _get_field(obj.value(), "model")
    if model_opt:
        var requested = String(model_opt.value())
        if requested != "":
            model = requested
    var temperature = 0.7
    var temp_opt = _get_field(obj.value(), "temperature")
    if temp_opt:
        try:
            temperature = Float64(py=Python.float(temp_opt.value()))
        except:
            pass
    var max_tokens = 4096
    var max_opt = _get_field(obj.value(), "max_tokens")
    if max_opt:
        try:
            max_tokens = Int(py=Python.int(max_opt.value()))
        except:
            pass

    return Optional[ChatRequest](ChatRequest(
        model=model,
        messages=msgs,
        temperature=temperature,
        max_tokens=max_tokens,
        stream=False,
    ))


def _last_user_message(request: ChatRequest) raises -> String:
    """The content of the last user message (echo mode reply)."""
    for i in range(len(request.messages) - 1, -1, -1):
        if request.messages[i].role == "user":
            return request.messages[i].content
    return ""


def _chat_response_json(
    content: String, model: String, prompt_tokens: Int, completion_tokens: Int
) raises -> String:
    """Serialize a chat reply as the API's JSON envelope."""
    var s = '{"content":' + _json_string(content)
    s += ',"model":' + _json_string(model)
    s += ',"usage":{"prompt_tokens":' + String(prompt_tokens)
    s += ',"completion_tokens":' + String(completion_tokens) + "}}"
    return s^


# ── /health ─────────────────────────────────────────────────────────


def health(req: NovaRequest) raises -> Response:
    """Liveness probe for the backend."""
    return json('{"status":"ok","service":"nova-chat"}')


# ── /api/models ─────────────────────────────────────────────────────


def models(req: NovaRequest) raises -> Response:
    """List the chat models available from the configured endpoint.

    Returns the default model configured via ``OPENAI_DEFAULT_MODEL``
    (or the Ollama default).  Deployments with a dynamic model catalog
    (e.g. Ollama ``/api/tags``) can extend this later.
    """
    var m = llm.default_model()
    var s = '{"models":[{"id":' + _json_string(m) + ',"name":' + _json_string(m) + "}]"
    s += ',"default":' + _json_string(m) + "}"
    return json(s)


# ── /api/chat (one-shot) ────────────────────────────────────────────


def chat_json(req: NovaRequest) raises -> Response:
    """One-shot chat: JSON request in, full JSON reply out."""
    var parsed = _parse_chat_request(req)
    if not parsed:
        return json(
            '{"error":"invalid chat request: messages[] with role/content required"}',
            400,
        )
    var request = parsed.value().copy()

    if llm.echo_mode():
        return json(_chat_response_json(_last_user_message(request), request.model, 0, 0))

    try:
        var provider = llm.provider()
        var resp = provider.chat(request)
        return json(_chat_response_json(
            resp.content, resp.model, resp.prompt_tokens, resp.completion_tokens
        ))
    except e:
        return json(
            '{"error":' + _json_string("provider error: " + String(e)) + "}",
            502,
        )


# ── /api/chat/stream (SSE) ──────────────────────────────────────────


def chat_stream(req: NovaRequest) raises -> Response:
    """Streaming chat via Server-Sent Events.

    Each content delta becomes a ``data:`` frame; the browser consumes
    it with ``fetch`` + ``ReadableStream`` (POST bodies rule out the
    bare ``EventSource`` API).
    """
    var parsed = _parse_chat_request(req)
    if not parsed:
        return json(
            '{"error":"invalid chat request: messages[] with role/content required"}',
            400,
        )
    var request = parsed.value().copy()

    if llm.echo_mode():
        return _echo_sse(_last_user_message(request))

    try:
        var provider = llm.provider()
        # True streaming: pull-driven SSE — each delta is forwarded to
        # the client as the upstream model produces it (typewriter
        # effect), instead of one burst after the reply completes.
        return provider.chat_to_sse_stream(request)
    except e:
        return json(
            '{"error":' + _json_string("provider error: " + String(e)) + "}",
            502,
        )


def _echo_sse(text: String) raises -> Response:
    """Echo mode SSE — emit a few small deltas to mirror a real LLM stream."""
    var ch = SseChannel()
    var split = Python.evaluate(
        "lambda s: [s[i:i+2] for i in range(0, len(s), 2)]"
    )
    var chunks = split(PythonObject(text))
    var count = Int(py=Python.evaluate("lambda x: len(x)")(chunks))
    for i in range(count):
        ch.push(SseEvent.message(String(chunks[PythonObject(i)])))
    ch.close()
    return stream_sse_response(ch^)


# ── OpenAPI docs ────────────────────────────────────────────────────


def _set_openapi_spec(spec: String) raises:
    """Cache the generated OpenAPI spec on the process-global sys module.

    Handlers are ``thin`` functions with no captured environment, so
    the spec (static for a given route table) is cached on ``sys``.
    """
    var sys_mod = Python.import_module("sys")
    sys_mod._nova_chat_openapi = PythonObject(spec)


def api_openapi(req: NovaRequest) raises -> Response:
    """Serve the cached OpenAPI 3.0 JSON document."""
    var sys_mod = Python.import_module("sys")
    return json(String(sys_mod._nova_chat_openapi))


def api_docs(req: NovaRequest) raises -> Response:
    """Serve the Swagger UI page (loads ``/openapi.json``)."""
    return html(swagger_ui_html())
