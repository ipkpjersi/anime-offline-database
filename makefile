SHELL    := /bin/bash
TAG_NAME := $(shell cat week.release)
YEAR     := $(shell echo $(TAG_NAME) | cut -d'-' -f1)
WEEK     := $(shell echo $(TAG_NAME) | cut -d'-' -f2)

# Directory with the logs of the auto-merge and of manual reviews, see the delta-report target.
REVIEW_LOGS ?= $(HOME)/modb-run/auto-merge-logs

ifndef GITHUB_USERNAME
	GITHUB_USERNAME := $(shell test -f ~/.github_username && cat ~/.github_username || (read -p "GitHub Username: " username && echo $$username > ~/.github_username && echo $$username))
endif

ifndef GITHUB_TOKEN
	GITHUB_TOKEN := $(shell test -f ~/.github_token && cat ~/.github_token || (read -sp "GitHub Personal Access Token: " token && echo $$token > ~/.github_token && echo $$token))
endif

export GH_TOKEN := $(GITHUB_TOKEN)

weekly: check-requirements check-schema git-auth release-notes create-weekly-update clean

delta: check-requirements git-auth delta-report create-delta-update clean

init-or-reset: git-auth
	@echo "Initializing or resetting anime-offline-database repo..."

	@set -euo pipefail; \
	gh release download latest --pattern 'anime-offline-database.jsonl' --clobber 1>/dev/null & \
	gh release download latest --pattern 'anime-offline-database.jsonl.zst' --clobber 1>/dev/null & \
	gh release download latest --pattern 'anime-offline-database-minified.json' --clobber 1>/dev/null & \
	gh release download latest --pattern 'anime-offline-database-minified.json.zst' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'anidb-minified.json' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'anidb-minified.json.zst' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'anilist-minified.json' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'anilist-minified.json.zst' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'animenewsnetwork-minified.json' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'animenewsnetwork-minified.json.zst' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'kitsu-minified.json' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'kitsu-minified.json.zst' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'myanimelist-minified.json' --clobber 1>/dev/null & \
	gh release download latest --dir ./dead-entries --pattern 'myanimelist-minified.json.zst' --clobber 1>/dev/null & \
	wait || $(MAKE) clean

	$(MAKE) clean

	@echo "Done."

check-requirements:
	@set -euo pipefail; \
	echo "" && \
	echo "Checking requirements." && \
	for tool in make bash set echo rm jsonschema gh git curl zstd python3; do \
		command -v $$tool >/dev/null 2>&1 || \
		{ echo "✘ not found: $$tool"; exit 1; }; \
		echo "✔ found: $$tool"; \
	done

check-schema:
	@echo "Validating JSON files against their schemas..."

	@set -euo pipefail; \
	jsonschema metaschema ./schemas

	@set -euo pipefail; \
	jsonschema validate ./schemas/anime-offline-database-minified.schema.json anime-offline-database-minified.json & \
	wait

	@set -euo pipefail; \
	jsonschema validate ./schemas/dead-entries.schema.json ./dead-entries/anidb-minified.json & \
	jsonschema validate ./schemas/dead-entries.schema.json ./dead-entries/anilist-minified.json & \
	jsonschema validate ./schemas/dead-entries.schema.json ./dead-entries/animenewsnetwork-minified.json & \
	jsonschema validate ./schemas/dead-entries.schema.json ./dead-entries/kitsu-minified.json & \
	jsonschema validate ./schemas/dead-entries.schema.json ./dead-entries/myanimelist-minified.json & \
	wait

	@echo "Done"

git-auth:
	@set -euo pipefail; \
	echo "Caching credentials..." && \
	echo "https://$(GITHUB_USERNAME):$(GITHUB_TOKEN)@github.com/${GITHUB_USERNAME}/anime-offline-database.git" > ~/.git-credentials && \
	git config --local credential.helper store && \
	echo "Credentials cached for the session." || $(MAKE) clean

# Generates release-notes.md from week.release and the statistics in README.md, unless it already has content.
# A hand-written release-notes.md is used as is, so a special release can still carry its own notes. The clean
# target empties the file after every run, so the next weekly update generates fresh notes again.
release-notes:
	@set -euo pipefail; \
	if [ -s release-notes.md ]; then \
		echo "Using the existing release-notes.md."; \
	else \
		echo "Generating release-notes.md for $(TAG_NAME)."; \
		ENTRIES="$$(sed -n 's/^The dataset consists of \*\*\([0-9]*\)\*\* entries.*/\1/p' README.md)"; \
		if [ -z "$$ENTRIES" ]; then \
			echo "Could not read the number of entries from README.md."; \
			exit 1; \
		fi; \
		printf '%s\n' \
			"Weekly update of the anime-offline-database dataset for week $(TAG_NAME)." \
			"" \
			"The dataset consists of $$ENTRIES entries." \
			"" \
			'Contains the full dataset (`anime-offline-database.jsonl` / `-minified.json` and their `.zst` variants) and the dead-entries files for anidb, anilist, animenewsnetwork, kitsu and myanimelist.' \
			> release-notes.md; \
	fi

create-weekly-update:
	@echo "Creating a weekly update."

	@set -euo pipefail; \
	git add README.md && \
	git commit -m "Updated entries ${YEAR} week ${WEEK}" && \
	git push && \
	git tag ${TAG_NAME} && \
	git push origin ${TAG_NAME} && \
	gh release create ${TAG_NAME} --verify-tag --latest --title "${TAG_NAME}" --notes-file release-notes.md || $(MAKE) clean

	@set -euo pipefail; \
	gh release upload ${TAG_NAME} anime-offline-database.jsonl 1>/dev/null & \
	gh release upload ${TAG_NAME} anime-offline-database.jsonl.zst 1>/dev/null & \
	gh release upload ${TAG_NAME} anime-offline-database-minified.json 1>/dev/null & \
	gh release upload ${TAG_NAME} anime-offline-database-minified.json.zst 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/anidb-minified.json 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/anidb-minified.json.zst 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/anilist-minified.json 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/anilist-minified.json.zst 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/animenewsnetwork-minified.json 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/animenewsnetwork-minified.json.zst 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/kitsu-minified.json 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/kitsu-minified.json.zst 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/myanimelist-minified.json 1>/dev/null & \
	gh release upload ${TAG_NAME} ./dead-entries/myanimelist-minified.json.zst 1>/dev/null & \
	wait || $(MAKE) clean

	@set -euo pipefail; \
	git tag -f latest && \
	git push -f origin latest && \
	gh release edit latest --notes-file release-notes.md || $(MAKE) clean

	@set -euo pipefail; \
	gh release upload latest anime-offline-database.jsonl --clobber 1>/dev/null & \
	gh release upload latest anime-offline-database.jsonl.zst --clobber 1>/dev/null & \
	gh release upload latest anime-offline-database-minified.json --clobber 1>/dev/null & \
	gh release upload latest anime-offline-database-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anidb-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anidb-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anilist-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anilist-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/animenewsnetwork-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/animenewsnetwork-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/kitsu-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/kitsu-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/myanimelist-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/myanimelist-minified.json.zst --clobber 1>/dev/null & \
	wait || $(MAKE) clean

	@echo "Done."

# Compares the published files of the latest release with the new ones and adds two logs to the deltas directory:
# the changes (delta-updates), and the changes with the complete merge and review logs (delta-full).
# Has to run before the upload, because that replaces the published files.
delta-report:
	@echo "Creating the delta logs."

	@set -euo pipefail; \
	curl -fsSL --retry 3 "https://github.com/${GITHUB_USERNAME}/anime-offline-database/releases/download/latest/anime-offline-database-minified.json.zst" | \
	zstd -dcq | \
	python3 scripts/delta-report.py - anime-offline-database-minified.json deltas "${TAG_NAME}" "${REVIEW_LOGS}" || \
	{ $(MAKE) clean; echo "Could not create the delta logs, nothing has been published."; exit 1; }

create-delta-update:
	@echo "Creating delta update."

	@set -euo pipefail; \
	git add README.md deltas && \
	git commit -m "Delta Update" && \
	git push && \
	git tag -f latest && \
	git push -f origin latest && \
	gh release edit latest --notes "" || $(MAKE) clean

	@set -euo pipefail; \
	gh release upload latest anime-offline-database.jsonl --clobber 1>/dev/null & \
	gh release upload latest anime-offline-database.jsonl.zst --clobber 1>/dev/null & \
	gh release upload latest anime-offline-database-minified.json --clobber 1>/dev/null & \
	gh release upload latest anime-offline-database-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anidb-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anidb-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anilist-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/anilist-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/animenewsnetwork-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/animenewsnetwork-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/kitsu-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/kitsu-minified.json.zst --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/myanimelist-minified.json --clobber 1>/dev/null & \
	gh release upload latest ./dead-entries/myanimelist-minified.json.zst --clobber 1>/dev/null & \
	wait || $(MAKE) clean

	@echo "Done."

clean:
	@echo "Cleaning up credentials..."
	@git config --unset credential.helper || true
	@rm ~/.github_username || true
	@rm ~/.github_token || true
	@rm ~/.git-credentials || true
	@rm release-notes.md && touch release-notes.md || true
	@echo "Cleanup successful!"
