VELA_SWIFT ?= $(shell if [ -x "$$HOME/.local/share/vela-toolchain/usr/bin/swift" ]; then echo "$$HOME/.local/share/vela-toolchain/usr/bin/swift"; else command -v swift; fi)

.PHONY: help build test app run smoke clean
.DEFAULT_GOAL := help

help:
	@echo "Vela make targets:"
	@echo "  make build   Build the package in debug configuration"
	@echo "  make test    Run the VelaCore Swift Testing suite"
	@echo "  make app     Build release Vela.app into dist/, lint, and ad-hoc sign it"
	@echo "  make run     Build Vela.app and open it"
	@echo "  make smoke   Build, launch in preview mode, probe panel and HUD windows, capture screenshots"
	@echo "  make clean   Remove .build and dist/"

build:
	$(VELA_SWIFT) build

test:
	$(VELA_SWIFT) test

app:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/build-app.sh

run: app
	open dist/Vela.app

smoke:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/verify-ui.sh

clean:
	rm -rf .build dist
