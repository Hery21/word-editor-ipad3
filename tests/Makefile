# Host-side tests for src/Core. Run from the repo root: make test-core
#
# Core is compiled with the Theos clang as x86-64 Linux code against GNUstep and gcc's libobjc
# (the "gcc" runtime). That gives blocks, literals, generics and nullability, but NOT ARC, so Core
# must be ARC-neutral: see docs/plan.md "Core rules".
THEOS ?= $(HOME)/theos
CLANG := $(THEOS)/toolchain/linux/iphone/bin/clang
GCC_INCLUDE := $(shell gcc -print-file-name=include)
GNUSTEP_FLAGS := $(shell gnustep-config --objc-flags | sed 's/-MMD -MP//; s/-fobjc-exceptions//')
CFLAGS := -target x86_64-unknown-linux-gnu -fobjc-runtime=gcc -fblocks -Wall -Werror \
	-Ihost-stub -I$(GCC_INCLUDE) $(GNUSTEP_FLAGS) -I../src/Core -Icore
LIBS := $(shell gnustep-config --base-libs) -lz
BUILD := build

CORE_SRC := $(wildcard ../src/Core/*.m)
TEST_SRC := $(wildcard core/*.m)
OBJS := $(patsubst %.m,$(BUILD)/%.o,$(subst ../,,$(CORE_SRC)) $(TEST_SRC))

$(BUILD)/%.o: %.m $(wildcard core/*.h ../src/Core/*.h)
	@mkdir -p $(dir $@)
	@echo CC $<
	@$(CLANG) $(CFLAGS) -c $< -o $@

$(BUILD)/src/Core/%.o: ../src/Core/%.m $(wildcard core/*.h ../src/Core/*.h)
	@mkdir -p $(dir $@)
	@echo CC $<
	@$(CLANG) $(CFLAGS) -c $< -o $@

# Always relink: deleting a test file must drop it from the binary.
$(BUILD)/core-tests: $(OBJS) FORCE
	@gcc $(OBJS) -o $@ $(LIBS)

# The PC command-line tool (PLAN.md task 1.7): Core plus tools/wecheck.m.
CORE_OBJS := $(patsubst %.m,$(BUILD)/%.o,$(subst ../,,$(CORE_SRC)))
$(BUILD)/tools/wecheck.o: ../tools/wecheck.m $(wildcard ../src/Core/*.h)
	@mkdir -p $(dir $@)
	@echo CC $<
	@$(CLANG) $(CFLAGS) -c $< -o $@

$(BUILD)/wecheck: $(CORE_OBJS) $(BUILD)/tools/wecheck.o
	@gcc $^ -o $@ $(LIBS)

.PHONY: test-core wecheck clean FORCE
wecheck: $(BUILD)/wecheck
FORCE:
test-core: $(BUILD)/core-tests
	./$(BUILD)/core-tests

clean:
	rm -rf $(BUILD)
