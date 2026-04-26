# init/postgres

此目录放置 **基础设施级** 初始化脚本，由 PostgreSQL 容器在首次创建数据库时自动执行。

## 边界规则

### 可以放
- 修复 PG 15+ 默认行为的兼容性脚本（如 public schema 权限）
- 修改 PostgreSQL 全局默认配置的 SQL

### 不要放
- 项目级建表语句、migration 脚本 → 各项目自己管理
- 多项目隔离的 CREATE DATABASE/ROLE → 按 SKILL 手动执行
- 业务数据初始化 → 各项目自己管理

## 注意

脚本仅在 `data/postgres` 目录为空时执行（即首次启动或完全重置后）。
后续重启不会重复执行。脚本按文件名字典序排列。
