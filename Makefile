VELA_SWIFT ?= $(shell if [ -x "$$HOME/.local/share/vela-toolchain/usr/bin/swift" ]; then echo "$$HOME/.local/share/vela-toolchain/usr/bin/swift"; else command -v swift; fi)

.PHONY: help build test app install run smoke design-lab clean
.DEFAULT_GOAL := help

help:
	@echo "Vela make targets:"
	@echo "  make build      Build the package in debug configuration"
	@echo "  make test       Run the VelaCore Swift Testing suite"
	@echo "  make app        Build release Vela.app into dist/, lint, and ad-hoc sign it"
	@echo "  make install    Build Vela.app, copy it to /Applications/Vela.app, and add it as a login item"
	@echo "  make run        Build Vela.app and open it"
	@echo "  make smoke      Build, launch in preview mode, probe panel and HUD windows, capture screenshots"
	@echo "  make design-lab Render named design variants to dist/design/ (VARIANTS=path overrides sample)"
	@echo "  make clean      Remove .build and dist/"

build:
	$(VELA_SWIFT) build

test:
	$(VELA_SWIFT) test

app:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/build-app.sh

install: app
	rm -rf /Applications/Vela.app
	ditto dist/Vela.app /Applications/Vela.app
	@"/Applications/Vela.app/Contents/MacOS/Vela" --register-login-item
	@echo "Installed /Applications/Vela.app. Quit and reopen Vela from the menu bar to use this build."

run: app
	open dist/Vela.app

smoke:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/verify-ui.sh

design-lab:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/design-lab.sh $(if $(VARIANTS),$(VARIANTS),design/design-variants.json)

clean:
	rm -rf .build dist
