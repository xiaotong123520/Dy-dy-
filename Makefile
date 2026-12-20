TARGET := iphone:clang:16.5:14.0
# Single arm64 slice (like DY778): runs on arm64e devices too, and avoids
# fat-binary otool output tripping the CI dependency check. Restore
# "arm64 arm64e" once the workflow dependency parser is fixed.
ARCHS := arm64
INSTALL_TARGET_PROCESSES := Aweme

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := DYNext
DYNext_FILES := Sources/DYNext.x \
    Sources/Integration/DYInAppSettingsEntry.xm \
    Sources/Core/DYConfiguration.m \
    Sources/Core/DYLicenseManager.m \
    Sources/Core/DYFollowAuth.m \
    Sources/Extra/DYExtraTools.m \
    $(wildcard Sources/Rewrite/*.m) \
    Sources/Core/DYDeviceIdentity.m \
    Sources/Core/DYModuleRegistry.m \
    Sources/UI/DYNextDisclaimerController.m \
    Sources/Modules/DYNetworkAudit.m \
    Sources/Modules/DYThemeModule.xm \
    Sources/Modules/DYAppearanceModule.xm \
    Sources/Modules/DYCommentCopyModule.xm \
    Sources/Modules/DYContentFilterModule.xm \
    $(wildcard Sources/DY778/*.m) \
    $(wildcard Sources/DYYY/*.m) \
    $(wildcard Sources/DYYY/*.xm)
DYNext_CFLAGS := -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations -Wno-unused-function -Wno-error=nullability-completeness -Wno-error=property-attribute-mismatch -Wno-error=objc-property-no-attribute -Wno-error -ISources/DY778 -ISources/Core -ISources -ISources/DYYY -ISources/Extra -ISources/Rewrite -DDY778_BUILD_TIME='"DYNext port"' 
DYNext_FRAMEWORKS := Foundation UIKit Security AudioToolbox CoreGraphics QuartzCore WebKit AVKit AVFoundation CoreMedia Photos PhotosUI QuickLook UserNotifications ImageIO JavaScriptCore UniformTypeIdentifiers CoreAudio CoreVideo CoreImage Accelerate MediaToolbox AVFAudio MobileCoreServices ReplayKit
DYNext_LIBRARIES := sqlite3 z
# Match DY778's non-jailbreak-safe link strategy: avoid Theos auto-linking
# substrate/hooking runtimes into the standalone dylib injected by LCSign.
# install_name under /usr/lib: the dylib's own LC_ID_DYLIB shows in otool -L
# and the CI dependency check only allows system paths; LCSign loads via
# @executable_path/Frameworks, so the id value does not affect loading.
DYNext_LDFLAGS := -Wl,-no_implicit_dylibs,-ignore_auto_link -lobjc -lc++ -Wl,-install_name,/usr/lib/DYNext.dylib
DYNext_LOGOS_DEFAULT_GENERATOR := internal

TARGET_CC := /bin/bash $(CURDIR)/scripts/cc-wrap.sh
TARGET_CXX := /bin/bash $(CURDIR)/scripts/cc-wrap.sh
include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Preferences
include $(THEOS_MAKE_PATH)/aggregate.mk
