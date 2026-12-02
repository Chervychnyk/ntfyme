APP := /Applications/ntfyme.app
DERIVED := build
BUILT := $(DERIVED)/Build/Products/Release/ntfyme.app
XCODEBUILD := xcodebuild -project ntfyme.xcodeproj -scheme ntfyme -derivedDataPath $(DERIVED) CODE_SIGNING_ALLOWED=NO

.PHONY: build test install clean

# Debug build, unsigned: a quick "does it compile" check.
build:
	$(XCODEBUILD) -configuration Debug build

# Model checks: token scoping, link allowlist, attachment names, decoding.
test:
	Tests/run.sh

# Release build, ad-hoc sign with the app's entitlements, and replace the installed app.
# The old app goes to the Trash because macOS App Management blocks overwriting it in place.
install:
	$(XCODEBUILD) -configuration Release build
	codesign --force --deep --options runtime --entitlements ntfyme/ntfyme.entitlements --sign - $(BUILT)
	-osascript -e 'quit app "ntfyme"'
	@while pgrep -xq ntfyme; do sleep 0.5; done
	@if [ -e $(APP) ]; then trash $(APP); fi
	ditto $(BUILT) $(APP)
	codesign --verify --deep $(APP)
	@echo "Installed $(APP)"

clean:
	rm -rf $(DERIVED)
