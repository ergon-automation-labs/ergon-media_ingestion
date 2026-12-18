SCRIPTS_DIRECTORY ?= $(abspath $(CURDIR)/../scripts)

.PHONY: setup help deps test dialyzer coverage check format clean release publish-release setup-hooks setup-db reset-db logs push-and-publish


##@ Setup commands
setup: init deps setup-hooks setup-db ## Set up project (deps.get + install git hooks + setup database)
	@echo "✓ Setup complete!"
	@echo ""
	@echo "Next steps:"
	@echo "  1. Configure .env with your database settings (if needed)"
	@echo "  2. Run: make test"
	@echo "  3. Start developing!"
	@echo ""

setup-db: ## Create and migrate test database (required for testing)
	@echo "Setting up test database..."
	@MIX_ENV=test $(MIX) ecto.create || true
	@MIX_ENV=test $(MIX) ecto.migrate
	@echo "✓ Test database created and migrations applied"

reset-db: ## Drop and recreate test database (useful for troubleshooting)
	@echo "⚠️  Resetting test database (dropping and recreating)..."
	@MIX_ENV=test $(MIX) ecto.drop || true
	@MIX_ENV=test $(MIX) ecto.create
	@MIX_ENV=test $(MIX) ecto.migrate
	@echo "✓ Test database reset complete"

init:
	@if [ ! -d .git ]; then git init; echo "Git initialized."; else echo "Git already initialized."; fi

_compile-impl:
	@LOG_FILE="/tmp/compile-ingestion-$$(date +%s).log"; \
	echo "Compiling ingestion and logging to $$LOG_FILE..."; \
	set -o pipefail; \
	$(MIX) compile 2>&1 | tee "$$LOG_FILE"; \
	rc=$$?; \
	echo "✓ Compilation log: $$LOG_FILE"; \
	exit $$rc

deps:
	$(MIX) deps.get

##@ Development commands
test: ## Run all tests
	$(MIX) test

dialyzer: deps ## Run static analysis
	$(MIX) dialyzer

coverage: ## Run tests with coverage
	$(MIX) coveralls

check: test credo ## Run all checks (test, credo, dialyzer)
	@echo "All checks passed!"

format: ## Format Elixir code
	$(MIX) format

clean: ## Clean build artifacts
	$(MIX) clean
	rm -rf _build cover

##@ Release commands
release: check ## Build OTP release locally
	@echo "==============================================="
	@echo "Building OTP release"
	@echo "==============================================="
	rm -rf _build/prod/rel/media_ingestion_bot
	MIX_ENV=prod $(MIX) release
	@echo ""
	@echo "✓ Release built successfully"
	@echo "Location: _build/prod/rel/media_ingestion_bot/"
	@echo ""

publish-release: release ## Build, package, and publish to GitHub
	@echo "==============================================="
	@echo "Publishing release to GitHub"
	@echo "==============================================="
	@echo ""

	@VERSION=$$(awk -F'"' '/version:/ {print $$2; exit}' mix.exs); \
	echo "Version: $$VERSION"; \
	echo "Creating release tarball..."; \
	tar -czf media_ingestion_bot-$$VERSION.tar.gz -C _build/prod/rel media_ingestion_bot/; \
	echo "✓ Tarball created: media_ingestion_bot-$$VERSION.tar.gz"; \
	echo ""; \
	echo "Creating GitHub release v$$VERSION..."; \
	gh release create v$$VERSION media_ingestion_bot-$$VERSION.tar.gz \
		--title "Release v$$VERSION" \
		--notes "Media Ingestion Bot Elixir release v$$VERSION." \
		--draft=false

	@$(MAKE) publish-deploy-event TARGET=both
##@ Normal workflow
push-and-publish: ## Push then publish release asset
	@git push && $(MAKE) publish-release

##@ Operations (deployed server logs)
logs: ## Tail server log with grc (auto-detected by repo name; make -C .. install-grc)
	@$(SCRIPTS_DIRECTORY)/tail_bot_log.sh


# Shared targets (push, credo, pre-push-cleanup, bump-version, git-push).
# Defined once in bot_army_infra so they cannot drift per repo.
BOT_ARMY_COMMON_MK := $(abspath $(CURDIR)/../bot_army_infra/make/common.mk)
ifeq ($(wildcard $(BOT_ARMY_COMMON_MK)),)
$(warning bot_army_infra not found at $(BOT_ARMY_COMMON_MK) - shared targets unavailable)
else
include $(BOT_ARMY_COMMON_MK)
endif
HELP_TITLE := Media Ingestion Bot
