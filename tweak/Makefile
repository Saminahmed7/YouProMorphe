TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = YouTube
ARCHS = arm64
PACKAGE_VERSION = 1.8.1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = YouMorphe

$(TWEAK_NAME)_FILES = Tweak.x YouMorphePrefs.m YouMorpheSettingsViewController.m YouMorpheSponsorBlock.m
$(TWEAK_NAME)_CFLAGS = -fobjc-arc -DYOUMORPHE_VERSION=\"$(PACKAGE_VERSION)\" -Wno-deprecated-declarations
$(TWEAK_NAME)_FRAMEWORKS = UIKit Foundation QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk
