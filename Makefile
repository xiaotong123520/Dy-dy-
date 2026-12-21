TARGET_CC := /bin/bash $(CURDIR)/scripts/dylite-cc.sh
TARGET_CXX := /bin/bash $(CURDIR)/scripts/dylite-cc.sh
TARGET := iphone:clang:16.5:14.0
ARCHS := arm64
INSTALL_TARGET_PROCESSES := Aweme

include $(THEOS)/makefiles/common.mk

TWEAK_NAME := DYLite
DYLite_FILES := $(wildcard Sources/DYLite/*.m) $(wildcard Sources/DYLite/*.xm) $(wildcard Sources/DY778/*.m)
DYLite_CFLAGS := -fobjc-arc -Wno-error -Wno-unused-function -Wno-unused-parameter -Wno-deprecated-declarations -ISources/DYLite -ISources/DY778
DYLite_FRAMEWORKS := Foundation UIKit AVFoundation AudioToolbox CoreMedia CoreVideo Photos PhotosUI QuartzCore ReplayKit MediaPlayer CoreGraphics MediaToolbox ImageIO UniformTypeIdentifiers Security WebKit AVKit QuickLook UserNotifications JavaScriptCore
DYLite_LIBRARIES := sqlite3 z
DYLite_LDFLAGS := -Wl,-no_implicit_dylibs,-ignore_auto_link -lobjc -Wl,-install_name,/usr/lib/DYLite.dylib
DYLite_LOGOS_DEFAULT_GENERATOR := internal

include $(THEOS_MAKE_PATH)/tweak.mk
