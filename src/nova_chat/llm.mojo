"""LLM provider configuration for the Nova Chat backend.

The backend talks to any OpenAI-compatible chat-completion endpoint
(OpenAI, vLLM, Ollama, LM Studio, local proxies).  Configuration is
read from environment variables at call time, mirroring how the
official OpenAI SDK reads ``OPENAI_API_KEY``:

- ``OPENAI_BASE_URL``      — base URL of the chat-completions endpoint
                             (default ``http://127.0.0.1:11434/v1``, a
                             local Ollama server).
- ``OPENAI_DEFAULT_MODEL`` — model used when a request leaves the
                             ``model`` field blank (default ``llama2``).
- ``OPENAI_API_KEY``       — bearer token; empty for local Ollama.
- ``NOVA_CHAT_ECHO``       — set to ``"1"`` to run in echo mode: the
                             backend answers locally instead of calling
                             an LLM.  Used by the test suite so tests
                             need no network or API key.
"""

from std.os import getenv

from nova.llm import OpenAICompatProvider


def default_base_url() -> String:
    """Base URL of the OpenAI-compatible endpoint (env override)."""
    return getenv("OPENAI_BASE_URL", "http://127.0.0.1:11434/v1")


def default_model() -> String:
    """Default chat model (env override, blank requests use it)."""
    return getenv("OPENAI_DEFAULT_MODEL", "llama2")


def echo_mode() -> Bool:
    """True when the backend should answer locally (test mode)."""
    return getenv("NOVA_CHAT_ECHO", "0") == "1"


def system_prompt() -> String:
    """The system message prepended to every conversation."""
    return (
        "You are Nova Chat, a helpful assistant served by the Nova "
        "web framework (Mojo). Answer concisely and in the user's "
        "language."
    )


def provider() raises -> OpenAICompatProvider:
    """Build the chat provider from the environment configuration.

    Each call constructs a transient provider (one-shot pattern used
    across Nova) so the process always picks up fresh env vars.
    """
    return OpenAICompatProvider(
        base_url=default_base_url(),
        default_model=default_model(),
        timeout_ms=120_000,
        env_var="OPENAI_API_KEY",
    )
