# 有限域契约验证

- 实现提交 `00c039849702aec007f84842231183ec595cfa49`，工具 `k v0.2.2-1-gad64ed9-dirty (runtime 2f7840622c2e)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为纯 K 固定表 items(value TEXT)，内存数据库、单参数插入、读行、计数、提交与回滚。可导出双页 SQLite 3 文件，最多 64 行，每行 57 字节。仅接受 :memory:，未实现通用 SQL、磁盘重开、锁及日志。
- [独立判据及枚举](model.k) 生成 240 个观察值，期望为真的有 58 个，为假的有 182 个。
- 输入边界为绑定索引 0 到 3 和长度 0 到 59，检查提交前读取、失败保持及回滚。
- 契约文件 SHA-256 为 `7c27a6f87308eca34af0ff7928e34f7c3a14214046f22c470fcb467a898098e7`。

## 结果

```text
states: 479 generated, 240 distinct, 0 left on queue, depth 2
actions (times enabled): Done=239 Evaluate=239
VERDICT: PASS
states: 481 generated, 241 distinct, 0 left on queue, depth 2
actions (times enabled): Done=240 Evaluate=240
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `    if st.op != 1 || index != 1 || value.len > 57 { return false; }` 改为 `    if st.op != 1 || index != 1 || value.len >= 57 { return false; }` 后，第 117 号观察值出现反例。预期 1，实际 0，后置条件 1。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
