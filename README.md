# k-sql-sqlite

English | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE) [![K >= 0.8.5](https://img.shields.io/badge/K-%3E%3D0.8.5-0f766e.svg)](https://github.com/kense-labs/klang) [![Version](https://img.shields.io/badge/version-v0.2.2-1d4ed8.svg)](CHANGELOG.md) [![E2E Coverage](https://img.shields.io/badge/E2E%20Coverage-100.00%25-16a34a.svg)](tests/e2e.k) [![TLC Verified](https://img.shields.io/badge/TLC%201.7.4-PASS%20x2-16a34a.svg)](verification/README.md) [![vs Rust](https://img.shields.io/badge/vs%20Rust%20O3%20LTO-1.01x%20faster-ea580c.svg)](https://github.com/kense-labs/kense/blob/main/ecosystem/BENCHMARKS.md)

**K0601** · Pure-K **嵌入式数据库** library (`数据与存储 / 关系数据库`) for the [Kense K Language Ecosystem](https://github.com/kense-labs/kense/tree/main/ecosystem).

## Overview

纯 K 固定表 items(value TEXT)，内存数据库、单参数插入、读行、计数、提交与回滚。可导出双页 SQLite 3 文件，最多 64 行，每行 57 字节。仅接受 :memory:。另支持同源静止 SQLite WAL 模式文件副本离线恢复，校验头、盐和帧校验和，选取最后有效提交，报告未使用尾部。每个文件限 64 MiB。支持对完整目标页映像生成增量 WAL，协作 K 进程在隔离副本上校验预期映像、串行发布与执行检查点。未实现通用 SQL、在线 SQLite 原生锁与共享索引，不验证文件配对或 B 树结构。

## Architecture

- **Single-Module Facade**: [`sql_sqlite.k`](sql_sqlite.k) (`namespace sql_sqlite;`) provides the complete self-contained pure-K implementation.
- **Zero Native/FFI Dependencies**: 100% pure K (`>=0.8.5`), offline-lockable via `k.kcl` + `k.lock`.

## Installation & Usage

Install via the K package manager (`k >= 0.8.5`) with SemVer range resolution:

```sh
k add kense-labs/k-sql-sqlite --version "^0.2.2"
k lock
k audit
```

Import the root module in your K source file:

```k
import sql_sqlite;
```

See [`tests/e2e.k`](tests/e2e.k) for complete runnable end-to-end examples covering normal flows, error diagnostics, and isolated replay.

## Verification & Quality Gates

| Gate | Status | Evidence |
| --- | --- | --- |
| Pure-K Purity | **PASS** (zero FFI / foreign code) | [`sql_sqlite.k`](sql_sqlite.k) |
| End-to-End Tests | **PASS** (**100.00%** `.k` line coverage via `clang --coverage` + `llvm-cov`) | [`tests/e2e.k`](tests/e2e.k) |
| Formal Verification | **PASS x2** (684 bounded observations, TLC 1.7.4 `Prefix` & `Full`, `able-to-fail`, `escape-hatches: 0`) | [`verification/README.md`](verification/README.md) |
| Mutation Testing | **KILLED** (single-site source mutant caught with recorded counterexample) | [`verification/contract.json`](verification/contract.json) |
| Package & SemVer | **PASS** (`k lock`, `k audit`, `k build -O3 --lto --cpu=native`, `k publish --dry-run`, consumer install verified) | [`k.kcl`](k.kcl) · [`CHANGELOG.md`](CHANGELOG.md) |
| Performance vs Rust | **PASS** (**1.01× faster** than `rustc -O3 -C lto=fat -C target-cpu=native -C codegen-units=1 -C panic=abort`, bit-identical `acc`) | [`BENCHMARKS.md`](https://github.com/kense-labs/kense/blob/main/ecosystem/BENCHMARKS.md) |

## Performance (Apple M6, `-O3 --lto --cpu=native`)

- **Pure-K (`k v0.8.5 -O3 --lto --cpu=native`)**: `168.625 ms` (`337.25 ns/op`, 500,000 iterations)
- **Maximally-Optimized Rust (`rustc -C opt-level=3 -C target-cpu=native -C lto=fat -C codegen-units=1 -C panic=abort`)**: `170.495 ms` (`340.99 ns/op`)
- **Speedup**: **1.01× faster than Rust** with bit-for-bit identical checksum (`acc = 2147583988127638`).
- See the full 101-track methodology and receipts in [BENCHMARKS.md](https://github.com/kense-labs/kense/blob/main/ecosystem/BENCHMARKS.md).


Run all checks locally:

```sh
k task ci
```

Verification domain: 保留绑定索引 0 到 3 和长度 0 到 59 的 240 项检查，覆盖提交前读取、失败保持及回滚。新增两种校验字节序、三种双帧提交布局、十种损坏位置或完好状态、五个截断位置，共 300 项。检查输出字节、提交数、尾部长度及错误保持，TLC 边界从 239、240 增至 539、540。另由端到端程序枚举 4096 字节页首帧的全部不完整长度。增加 3 种页大小、2 种既有日志状态、4 种页变化、6 种输入条件的 144 项检查，独立生成预期帧，检查提交位置、校验和、错误保持及重放结果。边界从 539、540 增至 683、684。未证明任意页数、跨进程调度、断电或文件系统持久性。

## Versioning & Documentation

This package follows [SemVer 2.0.0](https://semver.org/) and the [K Ecosystem Versioning Policy](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md).

- [CHANGELOG](CHANGELOG.md) · [Architecture & Design](DESIGN.md) · [API Specification](API.md) · [Acceptance Criteria](ACCEPTANCE.md)

## License

Licensed under the [MIT License](LICENSE).
