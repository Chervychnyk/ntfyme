APP := /Applications/ntfyme.app
DERIVED := build
BUILT := $(DERIVED)/Build/Products/Release/ntfyme.app
VERSION := $(shell sed -n 's/.*MARKETING_VERSION = \(.*\);/\1/p' ntfyme.xcodeproj/project.pbxproj | head -1)
ZIP := dist/ntfyme-$(VERSION).zip
XCODEBUILD := xcodebuild -project ntfyme.xcodeproj -scheme ntfyme -derivedDataPath $(DERIVED) CODE_SIGNING_ALLOWED=NO

.PHONY: build test app install dist clean

# Debug build, unsigned: a quick "does it compile" check.
build:
	$(XCODEBUILD) -configuration Debug build

# Model checks: token scoping, link allowlist, attachment names, decoding.
test:
	Tests/run.sh

# Release build, universal (Apple Silicon + Intel), ad-hoc signed with the
# app's entitlements (sandbox, network). The generic destination is what makes
# it universal; without it xcodebuild picks "My Mac" and builds one arch.
app:
	$(XCODEBUILD) -configuration Release -destination 'generic/platform=macOS' build
	codesign --force --deep --options runtime --entitlements ntfyme/ntfyme.entitlements --sign - $(BUILT)

# Replace the installed app. The old app goes to the Trash because macOS
# App Management blocks overwriting it in place.
install: app
	-osascript -e 'quit app "ntfyme"'
	@while pgrep -xq ntfyme; do sleep 0.5; done
	@if [ -e $(APP) ]; then trash $(APP); fi
	ditto $(BUILT) $(APP)
	codesign --verify --deep $(APP)
	@echo "Installed $(APP)"

# Zip for sharing (e.g. a GitHub release). ditto keeps the signature intact.
dist: app
	mkdir -p dist
	rm -f $(ZIP)
	ditto -c -k --keepParent $(BUILT) $(ZIP)
	@echo "Built $(ZIP)"

clean:
	rm -rf $(DERIVED) dist
