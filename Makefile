.PHONY: help test bin server smoke package upload publish build doc shell clean

help:
	@echo "Available commands:"
	@echo "  make test      - Run backend tests (echo mode, no LLM needed)"
	@echo "  make bin       - Build nova_chat_bin (links libpython)"
	@echo "  make server    - Build and run the backend on :8091"
	@echo "  make smoke     - End-to-end HTTP smoke test against :8091"
	@echo "  make package   - Precompile Mojo sources"
	@echo "  make upload    - Upload package to Prefix"
	@echo "  make publish   - Publish package to Prefix"
	@echo "  make build     - Build the conda package"
	@echo "  make doc       - Serve documentation"
	@echo "  make shell     - Open a shell"
	@echo "  make clean     - Clean output"

test:
	pixi run test

bin:
	pixi run bin

server:
	pixi run server

smoke:
	pixi run smoke

package:
	pixi run mojo precompile src/nova_chat/ -o nova_chat.mojoc

upload:
	export PREFIX_API_KEY=${PREFIX_API_KEY} & bash scripts/publish.sh

publish:
	export PREFIX_API_KEY=${PREFIX_API_KEY} & bash scripts/publish.sh

build:
	rattler-build build -r src -c https://conda.modular.com/max/ -c https://prefix.dev/mojo-force -c https://repo.prefix.dev/modular-community -c conda-forge --skip-existing=local

doc:
	mkdocs serve

shell:
	pixi shell

clean:
	rm -rf output/
