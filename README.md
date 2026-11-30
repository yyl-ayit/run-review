# 训练实验回归检查工具

比较基线和候选的训练日志，按训练步数定位指标退化、缺失记录和实验配置变化。核心解析和比较逻辑用 MoonBit 实现，文件读取通过 Node.js 完成。

## 试运行

需要支持 JavaScript 目标的 MoonBit 工具链和 Node.js。在项目根目录执行：

```sh
moon test --target js
node examples/check_cli.mjs
moon run cmd/main -- examples/baseline.jsonl examples/candidate.jsonl
```

示例报告会指出第 200 步的准确率下降和损失上升、候选缺少第 300 步，以及批量大小从 32 变为 64。报告输出到标准输出。退出码 0 表示没有检测到指标退化，1 表示检测到指标退化，2 表示输入或用法错误。示例预期返回 1。

## 日志格式

每行一个 JSON 对象。可选的配置行包含 `config` 对象。指标行包含唯一的非负整数 `step` 和 `metrics` 对象。使用 UTF-8 编码，支持 Windows 导出的 BOM 和 CRLF 换行。

```jsonl
{"config":{"seed":7,"batch_size":32}}
{"step":100,"metrics":{"accuracy":0.84,"loss":0.56}}
```

准确率以提高为改善，损失以降低为改善，默认绝对变化阈值为 0.01。其他指标检查是否缺失。配置差异和缺失记录单独报告，可供人工复核。

可在两个日志路径之后加 `--tolerance 0.05`，为本次比较调整绝对阈值。阈值须为有限非负数，只有向不利方向变化超过阈值的指标才记为退化。

在 CI 中需要同时检查数据完整性和实验配置时，加上 `--strict`。此模式下，发现缺失的训练步或指标，或者发现配置差异时也返回 1。阈值选项可以一起使用。

用 `--rules examples/metric-rules.json` 设置具体指标的阈值。每项需要 `direction`（`higher` 或 `lower`）和非负 `tolerance`。文件中的同名规则优先于默认规则。

默认输出 JSON。加 `--format markdown` 可生成带表格的报告，便于复制到实验记录。输出格式不影响退出码。

当两份日志重合太少时，指标变化可能无法代表整次训练。加 `--min-shared-steps 3` 可要求至少有三个重合步数；不足时仍输出报告，并返回 1。

命令行可以直接读取 `.csv` 文件，两侧可以混用 CSV 和 JSONL。CSV 需要唯一的 `step` 列，其余列是指标。空单元格视作缺失，重复步数或表头会报错。支持 UTF-8 BOM、CRLF、带引号的字段和双引号转义。CSV 不带实验配置，因此和含配置的 JSONL 比较时会报告配置差异。已有的 Python 转换示例仍可独立使用。

```sh
moon run cmd/main -- examples/baseline.jsonl examples/training.csv
```

示例的三个训练步指标一致，默认模式返回 0。

## 指标汇总、批量评估和 HTML 报告

加 `--summary` 后，报告记录共同训练步的范围、仅在一侧出现的步数，以及每个指标的改善、退化、缺失和最后一组共同数据。变化均值按候选值减基线值计算。没有方向规则的指标也可统计样本数、缺失和均值。

批量比较时，把一个基线和多个有唯一名称的候选写进 JSON 清单。相对路径以清单所在目录为准。某个候选无法读取或解析时，继续评估其余候选并在报告列出错误。整批有输入错误返回 2，否则有候选未通过检查返回 1，否则返回 0。

```sh
moon run cmd/main -- --batch examples/batch.json --summary --format html > report.html
```

示例有一份候选退化，预期退出码为 1。HTML 自包含，可在浏览器离线查看，不加载外部脚本或资源。单个比较同样支持 `--format html`。

当前使用合成数据演示。源码采用 Apache-2.0 许可证。
