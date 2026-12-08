ARCHS = armv7
TARGET = iphone:clang:6.1:6.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = RetroShuangpin6
RetroShuangpin6_FILES = Tweak.m ModeRegistry.m ../../RetroShuangpin.m
RetroShuangpin6_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics
RetroShuangpin6_LIBRARIES = sqlite3
RetroShuangpin6_CFLAGS = -fno-objc-arc

ifneq ($(strip $(LEGACY_LD)),)
RetroShuangpin6_LDFLAGS += --ld-path=$(LEGACY_LD) -mlinker-version=450 -Wl,-sdk_version,6.1 -Wl,-no_data_const -Wl,-no_fixup_chains
TARGET_CODESIGN_FLAGS = -S -Hsha1
endif

include $(THEOS_MAKE_PATH)/tweak.mk

after-stage::
	install -d "$(THEOS_STAGING_DIR)/Library/Application Support/RetroShuangpin6"
	install -m 644 ../../data/generated/*.sqlite "$(THEOS_STAGING_DIR)/Library/Application Support/RetroShuangpin6/"
