# k-sql-sqlite

K0601 · 嵌入式数据库 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

纯 K 固定表 items(value TEXT)，内存数据库、单参数插入、读行、计数、提交与回滚。可导出双页 SQLite 3 文件，最多 64 行，每行 57 字节。仅接受 :memory:。另支持同源静止 SQLite WAL 模式文件副本离线恢复，校验头、盐和帧校验和，选取最后有效提交，报告未使用尾部。每个文件限 64 MiB。支持对完整目标页映像生成增量 WAL，协作 K 进程在隔离副本上校验预期映像、串行发布与执行检查点。未实现通用 SQL、在线 SQLite 原生锁与共享索引，不验证文件配对或 B 树结构。

## 使用与验证

在消费项目运行 `k add kense-labs/k-sql-sqlite` 和 `k lock`，然后在源码中使用 `import sql_sqlite;`。

[实现](sql_sqlite.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

保留绑定索引 0 到 3 和长度 0 到 59 的 240 项检查，覆盖提交前读取、失败保持及回滚。新增两种校验字节序、三种双帧提交布局、十种损坏位置或完好状态、五个截断位置，共 300 项。检查输出字节、提交数、尾部长度及错误保持，TLC 边界从 239、240 增至 539、540。另由端到端程序枚举 4096 字节页首帧的全部不完整长度。增加 3 种页大小、2 种既有日志状态、4 种页变化、6 种输入条件的 144 项检查，独立生成预期帧，检查提交位置、校验和、错误保持及重放结果。边界从 539、540 增至 683、684。未证明任意页数、跨进程调度、断电或文件系统持久性。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
