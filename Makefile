ARCHS = arm64
TARGET = iphone:clang:latest:13.0

include $(THEOS)/makefiles/common.mk
TWEAK_NAME = BilliardModMenu
BilliardModMenu_FILES = Tweak.xm
BilliardModMenu_CFLAGS = -fobjc-arc
BilliardModMenu_FRAMEWORKS = UIKit
include $(THEOS_MAKE_PATH)/tweak.mk
