# 嵌入式数据库设计

## 责任范围

在关系数据库场景中处理连接与参数化语句，仅负责嵌入式数据库，向调用方交付类型行或受影响行数。同领域的其他功能保持独立，见[职责分工](https://github.com/kense-labs/kense/tree/main/ecosystem/tracks/sql.md)。

## 技术路径

- 建议采用互操作适配。先核对 ffi 已提供的能力，记录可以直接复用的接口和缺口。
- 依赖评审建议为「[k-error-context](https://github.com/kense-labs/k-error-context)」。这些引用只用于设计评审，不代表运行时依赖。
- 约束为「封装 SQLite 接口，不内置 ORM」。资源的归属、失败后的状态和释放时机须写入实现说明。

## 首版完成条件

提交最小调用示例，独立运行[验收用例](ACCEPTANCE.md)，记录 K 编译器版本、平台和失败输出。完成后在主仓库更新成熟度。
