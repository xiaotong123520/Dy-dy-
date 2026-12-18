TARGET := iphone:clang:latest:14.0
ARCHS := arm64 arm64e
INSTALL_TARGET_PROCESSES := Aweme

include $(THEOS)/makefiles/common.mk
TWEAK_NAME := DYNext
DYNext_FILES := Sources/DYNext.x Sources/Core/DYConfiguration.m Sources/Core/DYModuleRegistry.m Sources/Modules/DYNetworkAudit.m
DYNext_CFLAGS := -fobjc-arc -Wall -Wextra -Werror=return-type
DYNext_FRAMEWORKS := Foundation UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
SUBPROJECTS += Preferences
include $(THEOS_MAKE_PATH)/aggregate.mk
