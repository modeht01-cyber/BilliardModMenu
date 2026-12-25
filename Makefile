ARCHS = arm64
TARGET = iphone:clang:latest:13.0

include $(THEOS)/makefiles/common.mk
LIBRARY_NAME = BilliardModMenu
BilliardModMenu_FILES = Tweak.xm
BilliardModMenu_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
BilliardModMenu_FRAMEWORKS = UIKit
include $(THEOS_MAKE_PATH)/library.mk
