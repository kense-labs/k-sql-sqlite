# k-sql-sqlite

K 语言的嵌入式数据库库。**实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

纯 K 固定表 items(value TEXT)，内存数据库、单参数插入、读行、计数、提交与回滚。可导出双页 SQLite 3 文件，最多 64 行，每行 57 字节。仅接受 :memory:，未实现通用 SQL、磁盘重开、锁及日志。

## 使用

```k
import sql_sqlite from "kense-labs/k-sql-sqlite@main";
```

[实际接口](sql_sqlite.k) · [端到端调用示例](tests/e2e.k) · [有限域验证与反例](verification/README.md)

```sh
k run tests/e2e.k
k run verification/model.k
```

验证域为绑定索引 0 到 3 和长度 0 到 59，检查提交前读取、失败保持及回滚。 [原始设计](DESIGN.md)、[接口提案](API.md)与[验收规划](ACCEPTANCE.md)用于追踪后续工作，未覆盖的能力不计为已实现。
