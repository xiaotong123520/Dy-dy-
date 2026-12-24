# glass-assistant branch only: build GlassAssistant IPA via existing Dy-dy- workflow.
# Does not affect main/DYLite (this Makefile lives only on glass-assistant branch).
.PHONY: clean package
clean:
	rm -rf packages glass-assistant/.build
package:
	set -e; cd glass-assistant; \
	command -v xcodegen >/dev/null || brew install xcodegen; \
	if [ ! -f Assets.xcassets/AppIcon.appiconset/AppIcon.png ]; then swift make_icon.swift Assets.xcassets/AppIcon.appiconset/AppIcon.png; fi; \
	python3 ../gen_icons.py; \
	xcodegen generate; \
	xcodebuild -project QQGlassHelper.xcodeproj -scheme QQGlassHelper -sdk iphoneos -configuration Release -destination 'generic/platform=iOS' -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build; \
	mkdir -p ../packages Payload; \
	rm -rf Payload/QQGlassHelper.app; \
	ditto --noextattr --noqtn .build/DerivedData/Build/Products/Release-iphoneos/QQGlassHelper.app Payload/QQGlassHelper.app; \
	rm -rf Payload/QQGlassHelper.app/_CodeSignature; \
	zip -qry ../packages/GlassAssistant-unsigned.deb Payload; \
	ls -lh ../packages/
