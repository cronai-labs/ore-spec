.PHONY: setup lint commits workflows test check changelog clean

# The images CI runs, pinned by digest: a tag can be moved, a digest cannot.
# MegaLinter's tag must match the action's version in .github/workflows/code.yml.
MEGALINTER_IMAGE := ghcr.io/oxsecurity/megalinter-documentation:v10.2.0@sha256:ca4a68b4758b55dd34e2206911a9400023b250978174ea147068d9e959054e12
GIT_CLIFF_IMAGE := orhunp/git-cliff:2.14.2@sha256:1e696a381a1b0366bb6ccbb6bd4e50e73473fda88eab3a757b95e0d0d66c9531

setup:
	docker pull $(MEGALINTER_IMAGE)
	docker pull $(GIT_CLIFF_IMAGE)

# MegaLinter over the whole repository, as CI runs it (.mega-linter.yml). The
# image is published for linux/amd64 only; on Apple Silicon it runs emulated,
# and under QEMU shellcheck (also run by actionlint) is killed mid-run, which
# reads as a finding but is not one. Markdown, YAML and links are reliable
# there; CI is authoritative for the rest. The workspace is mounted read-only and the network is off: every enabled
# linter works offline, and the run leaves nothing behind.
lint:
	docker run --rm --platform linux/amd64 --network none \
	  --security-opt no-new-privileges:true \
	  -e MEGALINTER_UID="$$(id -u)" -e MEGALINTER_GID="$$(id -g)" -e HOME=/tmp \
	  -e VALIDATE_ALL_CODEBASE=true -e REPORT_OUTPUT_FOLDER=none \
	  -v "$(CURDIR):/tmp/lint:ro" \
	  $(MEGALINTER_IMAGE)

# The commits on this branch that main does not have, as CI checks them.
commits:
	.github/scripts/lint-commits.sh origin/main..HEAD

# The two required checks cannot be skipped or filtered away.
workflows:
	.github/scripts/check-workflows.sh

# The CI scripts' tests.
test:
	.github/scripts/check-description_test.sh

check: lint commits workflows test

# Usage: make changelog VERSION=v0.2.0
changelog:
	@test -n "$(VERSION)" || { echo "usage: make changelog VERSION=vX.Y.Z"; exit 2; }
	docker run --rm --user "$$(id -u):$$(id -g)" \
	  -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0=/app \
	  -v "$(CURDIR):/app" -w /app \
	  $(GIT_CLIFF_IMAGE) --tag $(VERSION) --output CHANGELOG.md

clean:
	rm -rf megalinter-reports
