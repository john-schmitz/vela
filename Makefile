VELA_SWIFT ?= $(shell if [ -x "$$HOME/.local/share/vela-toolchain/usr/bin/swift" ]; then echo "$$HOME/.local/share/vela-toolchain/usr/bin/swift"; else command -v swift; fi)
PROFILE_SAMPLES ?= 15
PROFILE_ITERATIONS ?= 100
PROFILE_TOLERANCE ?= 0.20
PROFILE_RUN = $(VELA_SWIFT) run -c release VelaProfiler

.PHONY: help build test profile profile-baseline profile-check app designer-app designer install install-designer run smoke clean
.DEFAULT_GOAL := help

help:
	@echo "Vela make targets:"
	@echo "  make build            Build the package in debug configuration"
	@echo "  make test             Run all Swift Testing suites"
	@echo "  make profile          Measure release-mode core workloads"
	@echo "  make profile-baseline Record a known-good local performance baseline"
	@echo "  make profile-check    Compare a new profile against the local baseline"
	@echo "  make app              Build release Vela.app into dist/, lint, and ad-hoc sign it"
	@echo "  make designer-app     Build release VelaDesigner.app (design playground) into dist/"
	@echo "  make designer         Build VelaDesigner.app and open it"
	@echo "  make install          Build Vela.app, copy it to /Applications/Vela.app, and add it as a login item"
	@echo "  make install-designer Build VelaDesigner.app and copy it to /Applications/VelaDesigner.app"
	@echo "  make run              Build Vela.app and open it"
	@echo "  make smoke            Build, launch in preview mode, probe panel and HUD windows, capture screenshots"
	@echo "  make clean            Remove .build and dist/"

build:
	$(VELA_SWIFT) build

test:
	$(VELA_SWIFT) test

profile:
	$(PROFILE_RUN) record --output dist/profile/current.json --samples $(PROFILE_SAMPLES) --iterations $(PROFILE_ITERATIONS)

profile-baseline:
	$(PROFILE_RUN) record --output dist/profile/baseline.json --samples $(PROFILE_SAMPLES) --iterations $(PROFILE_ITERATIONS)

profile-check:
	$(PROFILE_RUN) record --output dist/profile/current.json --samples $(PROFILE_SAMPLES) --iterations $(PROFILE_ITERATIONS)
	$(PROFILE_RUN) compare dist/profile/baseline.json dist/profile/current.json --tolerance $(PROFILE_TOLERANCE)

app:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/build-app.sh

designer-app:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/build-designer.sh

install: app
	rm -rf /Applications/Vela.app
	ditto dist/Vela.app /Applications/Vela.app
	@"/Applications/Vela.app/Contents/MacOS/Vela" --register-login-item
	@echo "Installed /Applications/Vela.app. Quit and reopen Vela from the menu bar to use this build."

install-designer: designer-app
	rm -rf /Applications/VelaDesigner.app
	ditto dist/VelaDesigner.app /Applications/VelaDesigner.app
	@echo "Installed /Applications/VelaDesigner.app."

run: app
	open dist/Vela.app

designer: designer-app
	open dist/VelaDesigner.app

smoke:
	VELA_SWIFT="$(VELA_SWIFT)" ./Scripts/verify-ui.sh


clean:
	rm -rf .build dist
