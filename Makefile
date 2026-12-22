TARGET := iphone:clang:9.3:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = WordEditor
WordEditor_FILES = $(wildcard src/UI/*.m src/Core/*.m)
WordEditor_FRAMEWORKS = UIKit CoreGraphics ImageIO QuartzCore
WordEditor_LIBRARIES = z
WordEditor_RESOURCE_DIRS = Resources
WordEditor_CFLAGS = -fobjc-arc -Isrc/Core -Wall -Werror

# `make DEVICE_TESTS=1` also builds the Core tests into the app, which then runs them on the iPad
# instead of the speed test and writes /var/mobile/Media/WordEditor/core-tests.txt.
ifeq ($(DEVICE_TESTS),1)
TEST_FILES = $(filter-out tests/core/RDTestMain.m,$(wildcard tests/core/*.m))
WordEditor_FILES += $(TEST_FILES)
WordEditor_CFLAGS += -DDEVICE_TESTS -Itests/core
# The tests manage memory by hand, as on the PC.
$(foreach f,$(TEST_FILES),$(eval $(f)_CFLAGS = -fno-objc-arc))
endif

include $(THEOS_MAKE_PATH)/application.mk

# Host-side checks. Not part of the app build.
FORMAT_FILES = $(wildcard src/*/*.m src/*/*.h tests/core/*.m tests/core/*.h tools/*.m)
CLANG_FORMAT = $(THEOS)/toolchain/linux/iphone/bin/clang-format

.PHONY: check test-core wecheck format format-check
# Everything that must be green before a commit: formatting, the Core tests, and the device build.
check: format-check test-core
	@$(MAKE) --no-print-directory all
test-core:
	@$(MAKE) --no-print-directory -C tests test-core
# The PC check tool: tests/build/wecheck [-o folder] file.docx...
wecheck:
	@$(MAKE) --no-print-directory -C tests wecheck
format:
	@$(CLANG_FORMAT) -i $(FORMAT_FILES)
format-check:
	@$(CLANG_FORMAT) --dry-run -Werror $(FORMAT_FILES)
