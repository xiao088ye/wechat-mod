TARGET := iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = WeChat
THEOS_PACKAGE_SCHEME = rootless
FINALPACKAGE = 1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WCLocate
WCLocate_FILES = Tweak.xm WCLocateSettingsVC.m WCLocateMapVC.m
WCLocate_CFLAGS = -fobjc-arc
WCLocate_FRAMEWORKS = UIKit MapKit CoreLocation

include $(THEOS_MAKE_PATH)/tweak.mk
