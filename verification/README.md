# 有限域契约验证

- 实现提交 `1e015105948d29e9ef20d93f951238e13c018cc2`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为纯 K 固定表 items(value TEXT)，内存数据库、单参数插入、读行、计数、提交与回滚。可导出双页 SQLite 3 文件，最多 64 行，每行 57 字节。仅接受 :memory:。另支持同源静止 SQLite WAL 模式文件副本离线恢复，校验头、盐和帧校验和，选取最后有效提交，报告未使用尾部。每个文件限 64 MiB。支持对完整目标页映像生成增量 WAL，协作 K 进程在隔离副本上校验预期映像、串行发布与执行检查点。未实现通用 SQL、在线 SQLite 原生锁与共享索引，不验证文件配对或 B 树结构。
- [独立判据及枚举](model.k) 生成 684 个观察值，期望为真的有 274 个，为假的有 410 个。
- 输入边界为保留绑定索引 0 到 3 和长度 0 到 59 的 240 项检查，覆盖提交前读取、失败保持及回滚。新增两种校验字节序、三种双帧提交布局、十种损坏位置或完好状态、五个截断位置，共 300 项。检查输出字节、提交数、尾部长度及错误保持，TLC 边界从 239、240 增至 539、540。另由端到端程序枚举 4096 字节页首帧的全部不完整长度。增加 3 种页大小、2 种既有日志状态、4 种页变化、6 种输入条件的 144 项检查，独立生成预期帧，检查提交位置、校验和、错误保持及重放结果。边界从 539、540 增至 683、684。未证明任意页数、跨进程调度、断电或文件系统持久性。
- 契约文件 SHA-256 为 `2f49d6a560e1393106e2d78fedac6ed893a5fe844350c44a5a2acda16353a875`。

## 结果

```text
states: 1367 generated, 684 distinct, 0 left on queue, depth 2
actions (times enabled): Done=683 Evaluate=683
VERDICT: PASS
states: 1369 generated, 685 distinct, 0 left on queue, depth 2
actions (times enabled): Done=684 Evaluate=684
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `if j + 1 == changed.len { store32(frame, 4, pages); }` 改为 `if j == 0 { store32(frame, 4, pages); }` 后，第 552 号观察值出现反例。预期 1，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
