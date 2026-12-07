APP := .build/Crier.app
SIGN_ID ?= -
# A real identity gets a secure timestamp, which notarization requires. Ad-hoc builds skip it so local
# builds never need the network.
TIMESTAMP := $(if $(filter -,$(SIGN_ID)),,--timestamp)
ARCHS ?=
ARCH_FLAGS := $(foreach arch,$(ARCHS),--arch $(arch))
ZIP ?= .build/Crier.zip
DMG ?= .build/Crier.dmg
DMGBUILD ?= dmgbuild
FORMAT_PATHS := Package.swift Sources Tests iphone/Crier iphone/CrierPhoneTests iphone/Widgets
# SWIFT_FLAGS adds compiler flags to the app build. The dev target sets CRIER_DRILL, and releases never do.
SWIFT_FLAGS ?=

# STORE=1 compiles the Mac App Store flavor, in its own scratch path so it never mixes with direct builds.
STORE ?=
STORE_SCRATCH_PATH := .build/store-scratch
STORE_FLAGS := -Xswiftc -DCRIER_STORE --scratch-path $(STORE_SCRATCH_PATH)
BUILD_FLAGS := -Xswiftc -warnings-as-errors $(SWIFT_FLAGS) $(if $(STORE),$(STORE_FLAGS)) $(ARCH_FLAGS)
# The Mac App Store build signs with the personal team's Apple Distribution identity and wraps the app in an
# installer package for upload. PROFILE is the downloaded Mac App Store Connect provisioning profile, and
# STORE_BUILD is the build number, which must rise with every upload.
TEAM_ID := U7L4P2YHWJ
BUNDLE_ID := com.dcadolph.crier
STORE_SIGN_ID ?= Apple Distribution: Douglas Adolph ($(TEAM_ID))
INSTALLER_ID ?= 3rd Party Mac Developer Installer: Douglas Adolph ($(TEAM_ID))
PROFILE ?=
STORE_BUILD ?=
PKG ?= .build/Crier.pkg
STORE_APP := .build/store/Crier.app
SANDBOX_APP := .build/sandbox/Crier.app
STORE_ENTITLEMENTS := Crier-store.entitlements
SIGNED_ENTITLEMENTS := .build/store/Crier.entitlements
PROFILE_PLIST := .build/store/profile.plist

ICON := art/app-icon.png
ICONSET := .build/AppIcon.iconset
ICNS := .build/AppIcon.icns

.PHONY: build test test-store lint format app zip dmg run install dev sandbox store-check store-preflight appstore kit-ios iphone iphone-test iphone-appstore clean

build:
	swift build -Xswiftc -warnings-as-errors

test: build
	swift test -Xswiftc -warnings-as-errors

test-store:
	swift test -Xswiftc -warnings-as-errors $(STORE_FLAGS)

lint:
	xcrun swift-format lint --strict --recursive $(FORMAT_PATHS)

format:
	xcrun swift-format format -i --recursive $(FORMAT_PATHS)

$(ICNS): $(ICON)
	rm -rf $(ICONSET)
	mkdir -p $(ICONSET)
	for size in 16 32 128 256 512; do \
		sips -z $$size $$size $(ICON) --out $(ICONSET)/icon_$${size}x$${size}.png >/dev/null; \
		sips -z $$((size * 2)) $$((size * 2)) $(ICON) --out $(ICONSET)/icon_$${size}x$${size}@2x.png >/dev/null; \
	done
	iconutil -c icns $(ICONSET) -o $(ICNS)

app: $(ICNS)
	swift build -c release $(BUILD_FLAGS)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$(swift build -c release $(BUILD_FLAGS) --show-bin-path)/Crier" $(APP)/Contents/MacOS/Crier
	cp Sources/Crier/Info.plist $(APP)/Contents/Info.plist
	cp $(ICNS) $(APP)/Contents/Resources/AppIcon.icns
	cp art/glyph.png art/glyph@2x.png art/bell.png $(APP)/Contents/Resources/
	codesign --force --options runtime --entitlements Sources/Crier/Crier.entitlements $(TIMESTAMP) \
		--sign "$(SIGN_ID)" $(APP)

zip: app
	rm -f $(ZIP)
	ditto -c -k --keepParent $(APP) $(ZIP)

# dmg refuses a dev build, since make dev writes the same app with the tornado drill.
dmg:
	@if strings $(APP)/Contents/MacOS/Crier | grep -q -e "Crier drill"; then \
		echo "$(APP) is a dev build. Run make app first."; exit 1; \
	fi
	rm -f $(DMG)
	$(DMGBUILD) -s dmg.py -D app=$(APP) "Crier" $(DMG)
	$(if $(filter-out -,$(SIGN_ID)),codesign --force --sign "$(SIGN_ID)" --timestamp $(DMG))

run: app
	-pkill -x Crier
	open $(APP)

# install builds, copies the app into /Applications, and launches it there. It needs a Developer ID in SIGN_ID,
# since macOS ties Accessibility to the signing team and an ad hoc build loses it on every rebuild.
install:
	@if [ "$(SIGN_ID)" = "-" ]; then echo "Set SIGN_ID to a Developer ID identity."; exit 1; fi
	$(MAKE) app SIGN_ID="$(SIGN_ID)"
	-osascript -e 'tell application id "com.dcadolph.crier" to quit'
	@for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -xq Crier || break; sleep 0.5; done
	ditto $(APP) /Applications/Crier.app
	open /Applications/Crier.app

# dev builds and launches the dev app with the Run Tornado Drill item in the bell menu.
dev:
	$(MAKE) app SWIFT_FLAGS="-Xswiftc -DCRIER_DRILL"
	-pkill -x Crier
	open $(APP)

# sandbox builds the store flavor under the store's sandbox, without the store's signature, so it can run here.
sandbox:
	$(MAKE) app APP=$(SANDBOX_APP) STORE=1
	$(MAKE) store-check APP=$(SANDBOX_APP)
	codesign --force --options runtime $(TIMESTAMP) --entitlements $(STORE_ENTITLEMENTS) --sign "$(SIGN_ID)" \
		$(SANDBOX_APP)

# store-check refuses a binary that still asks for Accessibility or carries the drill.
store-check:
	@! strings $(APP)/Contents/MacOS/Crier | grep -q -E 'AXIsProcessTrusted|Allow Accessibility|Crier drill' \
		|| { echo "$(APP) still asks for Accessibility or carries the drill" >&2; exit 1; }

# store-preflight refuses a certificate or profile from outside the personal team before anything is built.
store-preflight:
	@test -n "$(PROFILE)" || { echo "PROFILE=<path to the Mac App Store Connect .provisionprofile> is required" >&2; exit 1; }
	@test -n "$(STORE_BUILD)" || { echo "STORE_BUILD=<number above the last upload> is required" >&2; exit 1; }
	@for id in "$(STORE_SIGN_ID)" "$(INSTALLER_ID)"; do \
		security find-certificate -c "$$id" -p | openssl x509 -noout -subject 2>/dev/null | grep -q "OU *= *$(TEAM_ID)" \
			|| { echo "$$id is not a certificate of team $(TEAM_ID)" >&2; exit 1; }; \
	done
	@mkdir -p $(dir $(PROFILE_PLIST))
	@security cms -D -i "$(PROFILE)" > $(PROFILE_PLIST)
	@test "$$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' $(PROFILE_PLIST))" = "$(TEAM_ID).$(BUNDLE_ID)" \
		|| { echo "$(PROFILE) is not a profile for $(TEAM_ID).$(BUNDLE_ID)" >&2; exit 1; }

appstore: store-preflight
	$(MAKE) app APP=$(STORE_APP) STORE=1 SIGN_ID=- ARCHS="arm64 x86_64"
	$(MAKE) store-check APP=$(STORE_APP)
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(STORE_BUILD)" $(STORE_APP)/Contents/Info.plist
	cp "$(PROFILE)" $(STORE_APP)/Contents/embedded.provisionprofile
	# App Store processing refuses any file with the quarantine attribute a downloaded profile carries.
	xattr -cr $(STORE_APP)
	cp $(STORE_ENTITLEMENTS) $(SIGNED_ENTITLEMENTS)
	/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $(TEAM_ID).$(BUNDLE_ID)" $(SIGNED_ENTITLEMENTS)
	/usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $(TEAM_ID)" $(SIGNED_ENTITLEMENTS)
	codesign --force --options runtime --timestamp --entitlements $(SIGNED_ENTITLEMENTS) \
		--sign "$(STORE_SIGN_ID)" $(STORE_APP)
	@codesign -dv $(STORE_APP) 2>&1 | grep -q "TeamIdentifier=$(TEAM_ID)" \
		|| { echo "$(STORE_APP) is not signed by team $(TEAM_ID)" >&2; exit 1; }
	rm -f $(PKG)
	productbuild --component $(STORE_APP) /Applications --sign "$(INSTALLER_ID)" $(PKG)

# kit-ios builds CrierKit for iOS, so the library keeps compiling for the iPhone app.
kit-ios:
	xcodebuild -scheme CrierKit -destination 'generic/platform=iOS' -derivedDataPath .build/kit-ios -quiet build

# iphone generates the iPhone and iPad app's Xcode project and builds it for the simulator.
IPHONE_SIM ?= iPhone 17
iphone:
	cd iphone && xcodegen generate --quiet
	xcodebuild -project iphone/CrierPhone.xcodeproj -scheme CrierPhone \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath .build/iphone -quiet build

# IPHONE_DEST is the simulator iphone-test runs on. Pass an id when two simulators share a name.
IPHONE_DEST ?= platform=iOS Simulator,name=$(IPHONE_SIM)

# iphone-test runs the iPhone app's tests on the simulator IPHONE_DEST names.
iphone-test: iphone
	xcodebuild -project iphone/CrierPhone.xcodeproj -scheme CrierPhone \
		-destination '$(IPHONE_DEST)' -derivedDataPath .build/iphone -quiet test

# iphone-appstore archives a release build of the iPhone and iPad app and exports the package for App Store
# Connect to IPHONE_EXPORT, ready for Transporter. It submits nothing. Release signing is manual with the
# Apple Distribution certificate and the two App Store profiles made on the developer site, which Xcode
# finds in ~/Library/Developer/Xcode/UserData/Provisioning Profiles.
IPHONE_STORE := .build/iphone-store
IPHONE_ARCHIVE := $(IPHONE_STORE)/Crier.xcarchive
IPHONE_EXPORT := $(IPHONE_STORE)/export
IPHONE_EXPORT_OPTIONS := $(IPHONE_STORE)/ExportOptions.plist
iphone-appstore:
	cd iphone && xcodegen generate --quiet
	rm -rf $(IPHONE_STORE)
	mkdir -p $(IPHONE_STORE)
	xcodebuild -project iphone/CrierPhone.xcodeproj -scheme CrierPhone -configuration Release \
		-destination 'generic/platform=iOS' -derivedDataPath $(IPHONE_STORE)/data -quiet \
		archive -archivePath $(IPHONE_ARCHIVE)
	printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<plist version="1.0"><dict>' \
		'<key>method</key><string>app-store-connect</string>' \
		'<key>teamID</key><string>$(TEAM_ID)</string>' \
		'<key>signingStyle</key><string>manual</string>' \
		'<key>signingCertificate</key><string>Apple Distribution</string>' \
		'<key>manageAppVersionAndBuildNumber</key><false/>' \
		'<key>provisioningProfiles</key><dict>' \
		'<key>com.dcadolph.crier</key><string>Crier iOS App Store</string>' \
		'<key>com.dcadolph.crier.widgets</key><string>Crier Widgets iOS App Store</string>' '</dict>' \
		'<key>destination</key><string>export</string>' '</dict></plist>' > $(IPHONE_EXPORT_OPTIONS)
	xcodebuild -exportArchive -archivePath $(IPHONE_ARCHIVE) -exportPath $(IPHONE_EXPORT) \
		-exportOptionsPlist $(IPHONE_EXPORT_OPTIONS)

clean:
	rm -rf .build
