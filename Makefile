# HE Ops Package — Top-level Makefile
QNN_SDK_ROOT     := /home/yinrun/software/qualcomm/qairt/2.42.0.251225
QNN_INCLUDE      := $(QNN_SDK_ROOT)/include/QNN
QNN_TARGET_LIB   := $(QNN_SDK_ROOT)/lib/aarch64-android
HEXAGON_SDK      := /home/yinrun/software/qualcomm/Hexagon_SDK/6.4.0.2
HEXAGON_TOOLS    := $(HEXAGON_SDK)/tools/HEXAGON_Tools/19.0.04/Tools
ANDROID_NDK      := /home/yinrun/software/android-ndk-r29

PACKAGE_NAME     := HEOpsPackage
UNIFIED_LIB      := libQnnHtpHEOps.so
INTERFACE_SRC    := package/HEOpsInterface.cpp

OPS := $(shell cat package/op_list.txt 2>/dev/null | grep -v '^\#')
OP_SRCS := $(foreach op,$(OPS),$(wildcard ops/$(op)/HE*.cpp))
ALL_SRCS := $(INTERFACE_SRC) $(OP_SRCS)

COMMON_FLAGS := -std=c++17 -I$(QNN_INCLUDE) -fPIC -Wall -Wreorder     -Wno-missing-braces -Wno-unused-function -Wno-format     -Wno-unused-command-line-argument -fvisibility=default -stdlib=libc++     -DQNN_API="__attribute__((visibility(\"default\")))"     -D__QAIC_HEADER_EXPORT="__attribute__((visibility(\"default\")))"     -DTHIS_PKG_NAME=$(PACKAGE_NAME)

HEX_CXX := $(HEXAGON_TOOLS)/bin/hexagon-clang++
HEX_FLAGS := $(COMMON_FLAGS) -mv81 -mhvx -mhvx-length=128B -mhmx     -DUSE_OS_QURT -O2 -Wno-reorder -DPREPARE_DISABLED     -I$(HEXAGON_SDK)/rtos/qurt/computev81/include/qurt     -I$(HEXAGON_SDK)/rtos/qurt/computev81/include/posix     -I$(HEXAGON_SDK)/incs -I$(HEXAGON_SDK)/incs/stddef

ARM_CXX := $(ANDROID_NDK)/toolchains/llvm/prebuilt/linux-x86_64/bin/clang++     --target=aarch64-none-linux-android21     --sysroot=$(ANDROID_NDK)/toolchains/llvm/prebuilt/linux-x86_64/sysroot     -stdlib=libc++ -static-libstdc++
ARM_FLAGS := $(COMMON_FLAGS) -D__HVXDBL__ -I$(HEXAGON_TOOLS)/libnative/include     -ffast-math -DUSE_OS_LINUX -DANDROID -fomit-frame-pointer     -Wno-invalid-offsetof -Wno-unused-variable -Wno-unused-parameter
ARM_LDFLAGS := -L$(QNN_TARGET_LIB) -lQnnHtp -lQnnHtpPrepare

.PHONY: package gen-interface clean

gen-interface:
	python3 scripts/gen_interface.py

package: gen-interface
	@mkdir -p build/hexagon-v81 build/aarch64-android
	@echo "Building unified package: $(OPS)"
	$(HEX_CXX) $(HEX_FLAGS) -shared -o build/hexagon-v81/$(UNIFIED_LIB) $(ALL_SRCS)
	$(ARM_CXX) $(ARM_FLAGS) -shared -o build/aarch64-android/$(UNIFIED_LIB) $(ALL_SRCS) $(ARM_LDFLAGS)
	@echo "Done"

clean:
	rm -rf build
