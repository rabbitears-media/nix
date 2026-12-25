# CI runs these same targets. Every target but help needs nix with flakes.

NIX := nix --print-build-logs
SYSTEM = $(shell nix eval --impure --raw --expr builtins.currentSystem)

.DEFAULT_GOAL := help
.PHONY: help build test lint format update

help: ## Print this target list
	@grep -hE '^[a-z0-9-]+:.*##' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  %-10s %s\n", $$1, $$2}'

build: ## Build both packages for this system
	$(NIX) build --no-link .#rabbit-ears .#rabbit-ears-bin

test: ## Every check for this system: the packages, lint, and on Linux the NixOS VM test
	$(NIX) flake check --keep-going

lint: ## nixfmt, statix and deadnix
	$(NIX) build --no-link .#checks.$(SYSTEM).lint

format: ## nixfmt in place (the fix for the lint check's formatting)
	nix fmt

update: ## Point sources.json at the latest server release, or VERSION, with fresh hashes
	scripts/update.sh $(VERSION)
