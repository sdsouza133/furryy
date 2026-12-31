# Furryy developer commands. Run `make help` to list them.

# With only the Command Line Tools installed (no Xcode), the Swift Testing framework
# is not on the default search path, so point the build at it.
CLT_FRAMEWORKS := /Library/Developer/CommandLineTools/Library/Developer/Frameworks
CLT_LIBS := /Library/Developer/CommandLineTools/Library/Developer/usr/lib
ifeq ($(findstring CommandLineTools,$(shell xcode-select -p 2>/dev/null)),CommandLineTools)
TEST_FLAGS := -Xswiftc -F$(CLT_FRAMEWORKS) -Xlinker -F$(CLT_FRAMEWORKS) \
	-Xlinker -rpath -Xlinker $(CLT_FRAMEWORKS) -Xlinker -rpath -Xlinker $(CLT_LIBS)
endif

.PHONY: help build test run app gift open snapshot clean

help: ## List the commands
	@grep -E '^[a-z]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  make %-10s %s\n", $$1, $$2}'

build: ## Compile a debug build
	swift build

test: ## Run the unit tests
	swift test $(TEST_FLAGS)

run: ## Run the app straight from the build folder
	swift run Furryy

export PACKS

app: ## Build dist/Furryy.app
	./scripts/bundle.sh

gift: ## Build a disk image with a pet inside: make gift PACKS=folder
	./scripts/gift.sh

open: app ## Build the app and open it
	open dist/Furryy.app

snapshot: build ## Draw every pet in every mood to build/snapshots/pets.png
	.build/debug/Furryy --snapshot build/snapshots

clean: ## Remove build output
	swift package clean
