"""TestClient tests for the Nova Chat backend.

Runs in echo mode (``NOVA_CHAT_ECHO=1``, set by the pixi ``test``
task) so no LLM endpoint or API key is needed.  Covers liveness, the
model catalog, one-shot chat (incl. Chinese + multi-turn), SSE
streaming, validation, CORS and the OpenAPI docs — all in-process with
no sockets.
"""

from std.collections import List
from std.python import Python, PythonObject

from flare.http import Response, HeaderMap
from flare.http.cancel import Cancel

from nova.testing.client import TestClient, body_text

from nova_chat import llm
from nova_chat.app import build_app


# ── Assertion helpers ───────────────────────────────────────────────


def _assert(cond: Bool, msg: String) raises:
    if not cond:
        raise Error(msg)


def _assert_status(resp: Response, expected: Int, msg: String) raises:
    if resp.status != expected:
        raise Error(
            msg + ": expected " + String(expected) + ", got " + String(resp.status)
        )


def _str_to_bytes(s: String) raises -> List[UInt8]:
    var out = List[UInt8]()
    var p = s.unsafe_ptr()
    for i in range(s.byte_length()):
        out.append(p.unsafe_offset(i)[])
    return out^


def _json_headers() raises -> HeaderMap:
    var h = HeaderMap()
    h.set("Content-Type", "application/json")
    return h^


def _drain_stream(mut resp: Response) raises -> String:
    """Drain a streaming response's ``body_stream`` into one String."""
    var out = String()
    var src = resp.body_stream.take()
    var cancel = Cancel.never()
    while True:
        var maybe = src.next(cancel)
        if not maybe:
            break
        var chunk = maybe.value().copy()
        for i in range(len(chunk)):
            out += chr(Int(chunk[i]))
    return out^


def _json_loads_bytes(resp: Response) raises -> PythonObject:
    """Parse a response body as JSON, decoding UTF-8 bytes properly.

    ``body_text()`` maps each body byte to a char (Latin-1-ish), which
    garbles non-ASCII payloads — re-decoding the raw bytes as UTF-8
    keeps Chinese (and other UTF-8) content exact.
    """
    var text = String(unsafe_from_utf8=Span[UInt8, _](resp.body))
    var py_json = Python.import_module("json")
    return py_json.loads(PythonObject(text))


def _chat_body(messages: String) raises -> String:
    return '{"messages":[{"role":"user","content":"' + messages + '"}]}'


# ── Tests ───────────────────────────────────────────────────────────


def test_health() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var resp = client.get("/health")
    _assert_status(resp, 200, "GET /health")
    var b = body_text(resp)
    _assert(b.find('"status":"ok"') >= 0, "health body should be ok: " + b)


def test_models() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var resp = client.get("/api/models")
    _assert_status(resp, 200, "GET /api/models")
    var b = body_text(resp)
    _assert(b.find('"models"') >= 0, "models should carry a list: " + b)
    _assert(b.find('"default"') >= 0, "models should carry a default: " + b)


def test_chat_json() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var resp = client.post(
        "/api/chat",
        body=_str_to_bytes(_chat_body("你好,Nova!")),
        headers=_json_headers(),
    )
    _assert_status(resp, 200, "POST /api/chat")
    var obj = _json_loads_bytes(resp)
    var content = String(obj["content"])
    _assert(
        content == "你好,Nova!",
        "echo should reply with the Chinese message, got: " + content,
    )
    var py_check = Python.evaluate("lambda o: int('usage' in o and 'model' in o)")
    var ok = Int(py=py_check(obj))
    _assert(ok == 1, "reply should carry usage + model fields")


def test_chat_json_multiturn() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var body = (
        '{"messages":[{"role":"user","content":"hi"},'
        '{"role":"assistant","content":"hello"},'
        '{"role":"user","content":"ping"}]}'
    )
    var resp = client.post(
        "/api/chat", body=_str_to_bytes(body), headers=_json_headers()
    )
    _assert_status(resp, 200, "multi-turn POST /api/chat")
    var b = body_text(resp)
    _assert(
        b.find('"content":"ping"') >= 0,
        "echo should use the last user message: " + b,
    )


def test_chat_stream() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var resp = client.post(
        "/api/chat/stream",
        body=_str_to_bytes(_chat_body("stream me")),
        headers=_json_headers(),
    )
    _assert_status(resp, 200, "POST /api/chat/stream")
    var ct = String(resp.headers.get("Content-Type"))
    _assert(ct.find("text/event-stream") >= 0, "SSE content type: " + ct)
    var b = _drain_stream(resp)
    _assert(b.find("data:") >= 0, "SSE body should carry data: frames: " + b)
    # Echo mode now emits small deltas, so the text is split across frames.
    var join = Python.evaluate(
        "lambda s: ''.join(l[5:][1:] if l[5:].startswith(' ') else l[5:] "
        "for l in s.splitlines() if l.startswith('data:'))"
    )
    var text = String(join(b))
    _assert(text == "stream me", "SSE deltas should add up to the echo text: " + b)


def test_validation() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var r1 = client.post(
        "/api/chat", body=_str_to_bytes("not json"), headers=_json_headers()
    )
    _assert_status(r1, 400, "invalid JSON → 400")

    var r2 = client.post(
        "/api/chat",
        body=_str_to_bytes('{"model":"gpt-4o"}'),
        headers=_json_headers(),
    )
    _assert_status(r2, 400, "missing messages → 400")

    var r3 = client.post(
        "/api/chat/stream", body=_str_to_bytes(""), headers=_json_headers()
    )
    _assert_status(r3, 400, "empty stream body → 400")


def test_cors() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var h = HeaderMap()
    h.set("Origin", "http://localhost:3000")
    var resp = client.get("/api/models", headers=h^)
    _assert_status(resp, 200, "GET /api/models with Origin header")
    var ao = String(resp.headers.get("Access-Control-Allow-Origin"))
    _assert(
        ao.find("*") >= 0 or ao.find("localhost:3000") >= 0,
        "CORS header should be present, got: " + ao,
    )


def test_docs() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var spec = client.get("/openapi.json")
    _assert_status(spec, 200, "GET /openapi.json")
    var s = body_text(spec)
    _assert(s.find('"openapi":"3.0.3"') >= 0, "spec should be OpenAPI 3.0.3: " + s)
    _assert(s.find('"/api/chat"') >= 0, "spec should document /api/chat: " + s)

    var docs = client.get("/docs")
    _assert_status(docs, 200, "GET /docs")
    _assert(body_text(docs).find("swagger-ui") >= 0, "/docs should render Swagger UI")


def test_default_model_fallback() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var resp = client.post(
        "/api/chat",
        body=_str_to_bytes('{"messages":[{"role":"user","content":"ping"}]}'),
        headers=_json_headers(),
    )
    _assert_status(resp, 200, "POST /api/chat without model")
    var obj = _json_loads_bytes(resp)
    var model = String(obj["model"])
    var expected = llm.default_model()
    _assert(
        model == expected,
        "blank model should fall back to the configured default: got '"
        + model + "' want '" + expected + "'",
    )


def test_invalid_message_shape() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var r1 = client.post(
        "/api/chat",
        body=_str_to_bytes('{"messages":[{"role":"user"}]}'),
        headers=_json_headers(),
    )
    _assert_status(r1, 400, "message without content -> 400")

    var r2 = client.post(
        "/api/chat",
        body=_str_to_bytes('{"messages":{"role":"user","content":"x"}}'),
        headers=_json_headers(),
    )
    _assert_status(r2, 400, "messages must be a list -> 400")

    var r3 = client.post(
        "/api/chat/stream",
        body=_str_to_bytes('{"messages":[{"content":"x"}]}'),
        headers=_json_headers(),
    )
    _assert_status(r3, 400, "message without role -> 400 on stream route")


def test_stream_deltas() raises:
    var app = build_app()
    var client = TestClient.from_app(app)

    var resp = client.post(
        "/api/chat/stream",
        body=_str_to_bytes(_chat_body("你好世界")),
        headers=_json_headers(),
    )
    _assert_status(resp, 200, "POST /api/chat/stream with multiple deltas")
    var b = _drain_stream(resp)
    var count = Python.evaluate("lambda s: s.count('data:')")
    var frames = Int(py=count(b))
    _assert(frames >= 2, "stream should carry multiple frames: " + b)


# ── Runner ──────────────────────────────────────────────────────────


def main() raises:
    var total = 0
    var passed = 0

    var tests = List[String]()
    tests.append("test_health")
    tests.append("test_models")
    tests.append("test_chat_json")
    tests.append("test_chat_json_multiturn")
    tests.append("test_chat_stream")
    tests.append("test_validation")
    tests.append("test_cors")
    tests.append("test_docs")
    tests.append("test_default_model_fallback")
    tests.append("test_invalid_message_shape")
    tests.append("test_stream_deltas")

    for i in range(len(tests)):
        var name = tests[i]
        total += 1
        try:
            if name == "test_health":
                test_health()
            elif name == "test_models":
                test_models()
            elif name == "test_chat_json":
                test_chat_json()
            elif name == "test_chat_json_multiturn":
                test_chat_json_multiturn()
            elif name == "test_chat_stream":
                test_chat_stream()
            elif name == "test_validation":
                test_validation()
            elif name == "test_cors":
                test_cors()
            elif name == "test_docs":
                test_docs()
            elif name == "test_default_model_fallback":
                test_default_model_fallback()
            elif name == "test_invalid_message_shape":
                test_invalid_message_shape()
            elif name == "test_stream_deltas":
                test_stream_deltas()
            passed += 1
            print("  PASS " + name)
        except e:
            print("  FAIL " + name + ": " + String(e))

    print("")
    print(String(passed) + "/" + String(total) + " tests passed")
    if passed < total:
        raise Error("Some tests FAILED")
