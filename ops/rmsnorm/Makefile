# Standalone build for single-op testing
include ../../Makefile.inc

OP_NAME := HERmsNorm
PKG_NAME := HERmsNormPackage
LIB_NAME := libQnnHtpHERmsNorm.so
SRCS := HERmsNorm.cpp HERmsNormInterface.cpp

standalone: build/hexagon-v81/$(LIB_NAME) build/aarch64-android/$(LIB_NAME)

build/hexagon-v81/$(LIB_NAME): $(SRCS)
@mkdir -p build/hexagon-v81
$(HEX_CXX) $(HEX_FLAGS) -DTHIS_PKG_NAME=$(PKG_NAME) -shared -o $@ $^

build/aarch64-android/$(LIB_NAME): $(SRCS)
@mkdir -p build/aarch64-android
$(ARM_CXX) $(ARM_FLAGS) -DTHIS_PKG_NAME=$(PKG_NAME) -shared -o $@ $^ $(ARM_LDFLAGS)

clean:
rm -rf build

.PHONY: standalone clean
