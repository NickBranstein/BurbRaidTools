# make check      lint + tests (run before committing)
# make changelog  regenerate CHANGELOG.md from Data/Changelog.lua
# make package    check, then build .release/ with the BigWigs packager (no upload)

# The BigWigs packager, pinned and checksum-verified. To update: change the version,
# download it, and replace the checksum with `shasum -a 256` of the new release.sh.
PACKAGER_VERSION := v2.7.0
PACKAGER_SHA256  := 7790a5ff791ce307a0931b233a4ca0d53553c8583f1f49c19eeb43b95adc773c
PACKAGER         := .tools/packager-$(PACKAGER_VERSION).sh

# The packager needs bash 4.3+; macOS ships 3.2 (`brew install bash`).
BASH4 := $(firstword $(wildcard /opt/homebrew/bin/bash /usr/local/bin/bash) bash)

.PHONY: check lint test changelog package clean

check: lint test

lint:
	luacheck .

test:
	luajit tests/run.lua

changelog:
	luajit scripts/changelog.lua --write

# Local builds use the newest changelog entry as their release notes.
package: check $(PACKAGER)
	luajit scripts/changelog.lua --notes > RELEASE_NOTES.md
	$(BASH4) $(PACKAGER) -d

$(PACKAGER):
	mkdir -p .tools
	curl -fsSL -o $@.tmp https://raw.githubusercontent.com/BigWigsMods/packager/$(PACKAGER_VERSION)/release.sh
	echo "$(PACKAGER_SHA256)  $@.tmp" | shasum -a 256 -c -
	mv $@.tmp $@

clean:
	rm -rf .release .tools RELEASE_NOTES.md
