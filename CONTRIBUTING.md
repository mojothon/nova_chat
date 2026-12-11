# Contributing to Nova Chat

Thanks for helping improve Nova Chat. This project is a reference full-stack app built with Nova 5 (Mojo) and Next.js; keep changes small and verifiable.

## Development setup

```bash
pixi install
pixi run server          # builds nova_chat_bin (links libpython) and listens on :8091
cd frontend && npm install && npm run dev
```

Use `./start.sh` if you keep OpenAI-compatible settings in `nova_chat.env` or `~/.env`.

## Before you open a PR

1. Reproduce the problem with a test or a smoke check where possible.
2. Keep `pixi.toml` and `src/recipe.yaml` dependency pins in sync — consumers install from the recipe, not from the dev environment.
3. Run the full local gate:

```bash
pixi run test                   # 11 in-process tests (echo mode)
pixi run bin && pixi run smoke  # 8 HTTP steps, no LLM needed
cd frontend && npx tsc --noEmit
```

4. Update `README.md`, `docs/` and `CHANGELOG.md` when behaviour or configuration changes.

## Conventions

- Mojo code: named errors over raw strings, avoid needless copies, keep module boundaries (`handlers` → `llm`, not the reverse).
- Frontend: keep SSE parsing tolerant of CRLF and trailing frames; preserve the user's prompt on failure.
- Commits: describe the change and why; do not include credentials, generated binaries, or local `.env` files.

## Reporting bugs

Use the [bug report template](https://github.com/mojothon/nova_chat/issues/new?template=bug_report.yml) and include the version, component, expected behaviour and a minimal reproduction. Feature ideas go in the [feature request template](https://github.com/mojothon/nova_chat/issues/new?template=feature_request.yml).
