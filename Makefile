VELA_SWIFT ?= $(shell if [ -x "$$HOME/.local/share/vela-toolchain/usr/bin/swift" ]; then echo "$$HOME/.local/share/vela-toolchain/usr/bin/swift"; else command -v swift; fi)

PROFILE_BASELINE ?= Perf/baselines/macos-arm64-swift6.1.json
ARGS ?=

.PHONY: help build test app designer-app designer install install-designer run smoke profile profile-check profile-baseline profile-list profile-compare clean
.DEFAULT_GOAL := help

help:
	@echo "Vela make targets:"
	@echo "  make build            Build the package in debug configuration"
	@echo "  make test             Run the VelaCore, VelaLauncherUI, VelaDesigner, and VelaProfiling test suites"
	@echo "  make app              Build release Vela.app into dist/, lint, and ad-hoc sign it"
	@echo "  make designer-app     Build release VelaDesigner.app (design playground) into dist/"
	@echo "  make designer         Build VelaDesigner.app and open it"
	@echo "  make install          Build Vela.app, copy it to /Applications/Vela.app, and add it as a login item"
	@echo "  make install-designer Build VelaDesigner.app and copy it to /Applications/VelaDesigner.app"
	@echo "  make run              Build Vela.app and open it"
	@echo "  make smoke            Build, launch in preview mode, probe panel and HUD windows, capture screenshots"
	@echo "  make profile          Measure workloads without a baseline (ARGS: --filter ... --format json)"
	@echo "  make profile-check    Measure and gate against $(PROFILE_BASELINE)"
	@echo "  make profile-baseline Record a new baseline at $(PROFILE_BASELINE)"
	@echo "  make profile-list     List profiler workloads and thresholds"
	@echo "  make profile-compare  Compare two baselines (ARGS: --baseline old.json --current new.json)"
	@echo "  make clean            Remove .build and dist/"

build:
	$(VELA_SWIFT) build

test:
	$(VELA_SWIFT) test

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

# Build first, then run the release binary directly so build logs do not pollute profiler output.
define run_profiler
	$(VELA_SWIFT) build -c release --product VelaProfiler
	"$$( $(VELA_SWIFT) build -c release --product VelaProfiler --show-bin-path )/VelaProfiler" $(1) $(ARGS)
endef

profile:
	$(call run_profiler,run)

profile-check:
	$(call run_profiler,check --baseline "$(PROFILE_BASELINE)")

profile-baseline:
	$(call run_profiler,record --baseline "$(PROFILE_BASELINE)")

profile-list:
	$(call run_profiler,list)

profile-compare:
	$(call run_profiler,compare)

clean:
	rm -rf .build dist
