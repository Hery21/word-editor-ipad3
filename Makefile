TARGET := iphone:clang:9.3:9.0
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = WordEditor
WordEditor_FILES = $(wildcard src/UI/*.m src/Core/*.m)
WordEditor_FRAMEWORKS = UIKit
WordEditor_LIBRARIES = z
WordEditor_RESOURCE_DIRS = Resources
WordEditor_CFLAGS = -fobjc-arc -Isrc/Core -Wall -Werror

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
