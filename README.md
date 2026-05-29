# HE Ops Package — QNN HTP 自定义算子统一库

## 概述

本仓库是 Qualcomm QNN HTP 自定义算子的统一 op package。所有算子编译为单一 `.so` 文件，通过一个 `InterfaceProvider` 注册，部署时只需加载一个 package。

- 目标硬件：SM8850 (HTP v81, Hexagon DSP)
- QNN SDK：2.42.0
- Package 名：`HEOpsPackage`
- Interface Provider：`HEOpsInterfaceProvider`

## 目录结构

```
he_ops_package/
├── ops/                          ← 每个算子一个目录
│   ├── rmsnorm/
│   │   ├── HERmsNorm.cpp         ← kernel 实现（BEGIN_PKG_OP_DEFINITION）
│   │   ├── Makefile              ← 独立 .so 构建（单算子快速测试）
│   │   ├── test/                 ← 单算子功能验证
│   │   │   ├── model.cpp         ← 单 op model（qnn-net-run 用）
│   │   │   ├── gen_inputs.py     ← 生成测试输入
│   │   │   ├── validate.py       ← 精度验证
│   │   │   └── run.sh            ← 一键测试
│   │   └── benchmark/            ← 性能测试
│   ├── silu/
│   │   └── ...
│   └── <op_name>/
│       └── HE<OpName>.cpp
│
├── package/                      ← 统一 package 构建
│   ├── op_list.txt               ← 控制哪些 op 编入统一 .so（每行一个 op 名）
│   └── HEOpsInterface.cpp        ← 自动生成（勿手动编辑）
│
├── build/                        ← 统一 .so 产出
│   ├── hexagon-v81/libQnnHtpHEOps.so
│   └── aarch64-android/libQnnHtpHEOps.so
│
├── scripts/
│   └── gen_interface.py          ← 根据 op_list.txt 生成 Interface
│
├── Makefile                      ← 顶层构建
├── Makefile.inc                  ← 共享编译变量
└── README.md
```

## 构建

### 统一 .so（最终部署用）

```bash
make package
```

产出：`build/hexagon-v81/libQnnHtpHEOps.so` + `build/aarch64-android/libQnnHtpHEOps.so`

### 单算子独立 .so（开发调试用）

```bash
cd ops/rmsnorm && make standalone
```

产出：`ops/rmsnorm/build/hexagon-v81/libQnnHtpHERmsNorm.so`

## 添加新算子

1. 创建目录和 kernel 文件：
```bash
mkdir -p ops/<name>/{test,benchmark}
# 写 ops/<name>/HE<Name>.cpp
```

2. kernel 文件模板：
```cpp
#include "HTP/core/constraints.h"
#include "HTP/core/op_package_feature_support.h"
#include "HTP/core/op_register_ext.h"
#include "HTP/core/optimize.h"
#include "HTP/core/simple_reg.h"

BEGIN_PKG_OP_DEFINITION(PKG_<Name>);

template <typename T_Ttype>
int he<Name>Impl(T_Ttype &out, const T_Ttype &in);

// 必须注册 Tensor variant（quant fallback）
DEF_PACKAGE_OP((he<Name>Impl<Tensor>), "HE<Name>")
DEF_PACKAGE_OP_AND_COST_AND_FLAGS((he<Name>Impl<PlainFloatTensor>),
                                  "HE<Name>", SNAIL, Flags::RESOURCE_HVX)
DEF_PACKAGE_OP_AND_COST_AND_FLAGS((he<Name>Impl<PlainFloat16Tensor>),
                                  "HE<Name>", SNAIL, Flags::RESOURCE_HVX)

DEF_TENSOR_PROPERTIES(Op("HE<Name>", "in0"), Flat("*"), MainMemory("*"))

template <typename T_Ttype>
int he<Name>Impl(T_Ttype &out, const T_Ttype &in) {
    out.set_dims(in);
    // ... 实现 ...
    return GraphStatus::Success;
}

END_PKG_OP_DEFINITION(PKG_<Name>);
```

3. 加入统一 package：
```bash
echo "<name>" >> package/op_list.txt
make package
```

## 设备部署和测试

### 统一 .so 部署

```bash
adb push build/hexagon-v81/libQnnHtpHEOps.so /data/local/tmp/
adb push build/aarch64-android/libQnnHtpHEOps.so /data/local/tmp/test/
```

### qnn-net-run 调用

```bash
qnn-net-run \
  --backend /data/local/tmp/libQnnHtp.so \
  --model /data/local/tmp/test/libModel.so \
  --input_list /data/local/tmp/test/input_list.txt \
  --output_dir /data/local/tmp/test/output \
  --use_native_input_files \
  --use_native_output_files \
  --op_packages /data/local/tmp/test/libQnnHtpHEOps.so:HEOpsInterfaceProvider:CPU,/data/local/tmp/libQnnHtpHEOps.so:HEOpsInterfaceProvider:HTP
```

## 关键约束和经验

### 必须遵守

- **Op 命名**：所有 op 用 `HE` 前缀（如 `HERmsNorm`），避免与 QNN 内置 op 冲突
- **Package 名**：统一 .so 用 `HEOpsPackage`，独立 .so 用 `HE<Name>Package`
- **model.so**：用 `getGraphInfoFromModels()` 返回 graph info，**不要**调 `model.finalize()`
- **qnn-net-run**：fp16 graph 必须加 `--use_native_input_files --use_native_output_files`
- **输出文件名**：加了 native flags 后输出是 `output_native.raw`（不是 `output.raw`）
- **Tensor variant**：必须注册 `Tensor` variant（quant fallback），否则 graph finalize 报 1002
- **DEF_TENSOR_PROPERTIES**：用 `Flat("*"), MainMemory("*")`

### 设备注意事项

- 运行前确认无 `qnn_llama_runner` 占用 HTP：`pkill -9 -f qnn_llama_runner`
- `ADSP_LIBRARY_PATH` 用分号分隔：`"/data/local/tmp;/vendor/dsp/cdsp"`
- hex .so 放 `/data/local/tmp/`（ADSP_LIBRARY_PATH 能找到的位置）

### 验收标准

- cosine similarity ≥ 0.999
- max absolute error ≤ 1e-3
- 对比基准：numpy fp32 计算 → cast to fp16

## 已实现的算子

| Op | 文件 | 数学定义 | 状态 |
|----|------|---------|------|
| HERmsNorm | ops/rmsnorm/ | x·rsqrt(mean(x²)+ε)·w | ✅ |
| HESiLU | ops/silu/ | x·σ(x) | ✅ |
| HESwiGLU | ops/swiglu/ | silu(gate)·up | ✅ |
| HESoftmax | ops/softmax/ | exp(x-max)/Σexp(x-max) | ✅ |
| HERoPE | ops/rope/ | x·cos(θ)+rotate(x)·sin(θ) | ✅ |
| HEAdd | ops/add/ | a + b | ✅ |
| HEMul | ops/mul/ | a * b | ✅ |
| HESub | ops/sub/ | a - b | ✅ |
| HEDiv | ops/div/ | a / b | ✅ |

## 环境要求

- QNN SDK: `/home/yinrun/software/qualcomm/qairt/2.42.0.251225`
- Hexagon SDK: `/home/yinrun/software/qualcomm/Hexagon_SDK/6.4.0.2` (tools 19.0.04)
- Android NDK: `/home/yinrun/software/android-ndk-r29`
- Device: SM8850, serial `204cbd30`
