TARGET := iphone:clang:latest:15.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = FloatingMenu

FloatingMenu_FILES = Tweak.mm FloatingMenu.mm HarikiPythonBridge.mm ESPOverlay.mm MemoryPatch.mm
FloatingMenu_CFLAGS = -fobjc-arc
FloatingMenu_FRAMEWORKS = UIKit Foundation QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk