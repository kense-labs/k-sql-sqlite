# 有限域契约验证

- 实现提交 `08935adb8ec5ba22f9047509162b2bdabd1e9bd2`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为纯 K 固定表 items(value TEXT)，内存数据库、单参数插入、读行、计数、提交与回滚。可导出双页 SQLite 3 文件，最多 64 行，每行 57 字节。仅接受 :memory:。另支持同源静止 SQLite WAL 模式文件副本离线恢复，校验头、盐和帧校验和，选取最后有效提交，报告未使用尾部。每个文件限 64 MiB。未实现通用 SQL、在线重开、写日志、锁与检查点，不验证文件配对或 B 树结构。
- [独立判据及枚举](model.k) 生成 540 个观察值，期望为真的有 250 个，为假的有 290 个。
- 输入边界为保留绑定索引 0 到 3 和长度 0 到 59 的 240 项检查，覆盖提交前读取、失败保持及回滚。新增两种校验字节序、三种双帧提交布局、十种损坏位置或完好状态、五个截断位置，共 300 项。检查输出字节、提交数、尾部长度及错误保持，TLC 边界从 239、240 增至 539、540。另由端到端程序枚举 4096 字节页首帧的全部不完整长度。未证明任意页数、硬件断电和并发行为。
- 契约文件 SHA-256 为 `86db610d6efd21ccd30ec2767af4e7eb073f0f3057bcdce64aedcaf8525c02e8`。

## 结果

```text
states: 1079 generated, 540 distinct, 0 left on queue, depth 2
actions (times enabled): Done=539 Evaluate=539
VERDICT: PASS
states: 1081 generated, 541 distinct, 0 left on queue, depth 2
actions (times enabled): Done=540 Evaluate=540
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `if pages != 0 { r.frames` 改为 `if pages != 0 && i == 0 { r.frames` 后，第 480 号观察值出现反例。预期 1，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
