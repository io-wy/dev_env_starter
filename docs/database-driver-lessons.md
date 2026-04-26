# Go 数据库驱动踩坑记录

> gateyes 项目开发过程中遇到的真实问题及解决方案，供后续项目参考。

## 1. PostgreSQL：lib/pq 不支持 scram-sha-256

### 现象

```
pq: password authentication failed for user "dev_user" (28P01)
```

即使用户名密码完全正确、容器内外都能连接，Go 程序就是连不上。

### 根因

PostgreSQL 14+ 默认认证方式从 `md5` 改为 `scram-sha-256`。`github.com/lib/pq` 驱动 **不支持** SCRAM 认证，只支持 `md5` 和 `password`（明文）。

### 诊断方法

```
# 查看当前认证方式
docker exec -it <pg容器> psql -U postgres -c "SHOW password_encryption;"

# 查看 pg_hba.conf 配置
docker exec -it <pg容器> cat /var/lib/postgresql/data/pg_hba.conf | grep -v "^#" | grep -v "^$"
```

如果看到 `scram-sha-256`，则 `lib/pq` 无法连接。

### 解决方案

**推荐：换驱动为 `pgx`**

```go
import _ "github.com/jackc/pgx/v5/stdlib"

// driverName 返回 "pgx" 而非 "postgres"
sql.Open("pgx", "host=localhost port=5432 user=xxx password=xxx dbname=xxx sslmode=disable")
```

pgx/v5 原生支持 SCRAM-SHA-256，API 兼容 `database/sql` 接口。

**备选：修改 pg_hba.conf 降级为 md5**（不推荐，安全性降低）

## 2. PostgreSQL：localhost vs 127.0.0.1 导致认证失败

### 现象

```go
// 失败
sql.Open("pgx", "host=127.0.0.1 port=5432 user=dev_user password=dev_pw_2026 dbname=dev_db sslmode=disable")

// 成功
sql.Open("pgx", "host=localhost port=5432 user=dev_user password=dev_pw_2026 dbname=dev_db sslmode=disable")
```

### 根因

PostgreSQL 的 `pg_hba.conf` 按**连接类型**（host/local）和**地址**分别配置认证方式：

```
local    all   all              md5              # Unix socket → 走 md5
host     all   all   ::1/128    md5              # IPv6 localhost → 走 md5
host     all   all   0.0.0.0/0  scram-sha-256    # IPv4 → 走 SCRAM
```

当 `host=localhost` 时，pgx 优先走 IPv6 `::1`（匹配 md5 规则）或 Unix socket。
当 `host=127.0.0.1` 时，强制走 IPv4（匹配 scram-sha-256 规则）。

### 结论

Go 程序连 PostgreSQL 时，DSN 中的 host 应根据 pg_hba.conf 的认证规则选择：
- 如果 IPv4 规则用 scram-sha-256 → 用 `host=localhost`
- 如果所有规则都是 md5 → 两者都可以

## 3. MySQL：TEXT 列不能做 PRIMARY KEY

### 现象

```
Error 1170 (42000): BLOB/TEXT column 'version' used in key specification without a key length
```

### 根因

MySQL 的 InnoDB 引擎要求索引列（含 PRIMARY KEY）必须指定最大长度。`TEXT` 类型没有长度限制，不能直接做主键。

SQLite 和 PostgreSQL 都支持 `TEXT PRIMARY KEY`。

### 解决方案

```go
versionCol := "TEXT"
if driver == "mysql" {
    versionCol = "VARCHAR(255)"
}
// CREATE TABLE schema_migrations (version <versionCol> PRIMARY KEY, ...)
```

在 `db.go` 的 `Migrate` 方法中按 driver 切换列类型。

## 4. MySQL：CREATE INDEX IF NOT EXISTS 在事务中报语法错误

### 现象

```
Error 1064 (42000): You have an error in your SQL syntax near 'CREATE INDEX IF NOT EXISTS ...'
```

### 根因

MySQL 的 `CREATE INDEX` 语句是 **隐式 COMMIT** 操作（DDL 语句），在显式事务 (`BEGIN`/`COMMIT`) 中执行时会报错。SQLite 和 PostgreSQL 没有这个限制。

迁移文件（按 SQLite 语法编写）把 `CREATE TABLE` 和 `CREATE INDEX` 放在同一个事务中，MySQL 不支持。

### 解决方案（未实施，仅记录）

方案 A：分离 DDL 语句，每个迁移文件中 `CREATE INDEX` 不放在事务中执行
方案 B：为每种数据库维护独立的迁移文件集
方案 C：在 `Migrate` 方法中按分号切分 SQL，对 DDL 语句单独执行

## 5. 驱动选型建议

| 数据库     | 推荐驱动                       | 不推荐       | 原因                   |
|-----------|-------------------------------|-------------|------------------------|
| SQLite    | `modernc.org/sqlite`          | —           | 纯 Go，无 CGO          |
| PostgreSQL| `github.com/jackc/pgx/v5`     | `lib/pq`    | pgx 支持 SCRAM，活跃维护 |
| MySQL     | `github.com/go-sql-driver/mysql` | —        | 官方推荐                |

### pgx 接入方式

```go
import _ "github.com/jackc/pgx/v5/stdlib"

// 通过 database/sql 标准接口使用，无需改业务代码
sql.Open("pgx", dsn)
```

pgx 同时提供原生高性能 API（`pgxpool` 等），但对大多数项目 `database/sql` + `pgx/stdlib` 足够。
