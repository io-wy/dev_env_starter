# PostgreSQL 认证机制速查

## pg_hba.conf 认证方法

PG 通过 `pg_hba.conf` 控制客户端认证，**按顺序匹配第一条规则**：

| 方法 | 说明 | 适用场景 |
|------|------|----------|
| `trust` | 无需密码直接连接 | 容器内部 local 连接 |
| `scram-sha-256` | SCRAM-SHA-256 加密认证 | **PG 10+ 默认**，外部连接 |
| `md5` | MD5 加密认证 | 旧版本默认 |
| `password` | 明文密码（不安全） | 仅调试用 |
| `peer` | 操作系统用户名匹配 | local socket 连接 |

## 本地开发环境的 pg_hba.conf

`postgres:16-alpine` 容器默认生成：

```
local   all   all                     trust        # 容器内 socket 连接，无需密码
host    all   all   127.0.0.1/32      trust        # 容器内 TCP localhost
host    all   all   ::1/128           trust        # 容器内 IPv6
host    all   all   all               scram-sha-256 # 外部连接，需要密码
```

**关键陷阱**：容器内 `docker exec` 走 `trust` 所以不验密码，但从宿主机 `127.0.0.1:5432` 连走 `scram-sha-256`。两者行为不同。

## 常见错误排查

### `password authentication failed for user "dev_user"`

检查链：
1. 确认 `.env` 中 `POSTGRES_PASSWORD` 与连接串中的密码一致
2. `.env` 值不要加引号（`POSTGRES_PASSWORD=dev_pw_2026`，不是 `POSTGRES_PASSWORD="dev_pw_2026"`）
3. 密码前后不要有空格
4. 确认用户存在：`docker exec dev-postgres psql -U dev_user -c "\du"`
5. 确认密码 hash 存在：`docker exec dev-postgres psql -U dev_user -c "SELECT rolpassword FROM pg_authid WHERE rolname='dev_user';"`

### `FATAL: database "xxx" does not exist`

PG 容器启动时由 `POSTGRES_DB` 环境变量创建默认库。如果 `.env` 修改了 `POSTGRES_DB` 但 data 目录已有数据，新库名不会生效——需要重置 data。

### `connection refused`

1. 容器是否 running：`docker compose ps`
2. 端口映射是否正确：`docker port dev-postgres`
3. 用 `127.0.0.1` 而非 `localhost`（部分驱动对 localhost 走 Unix socket 而非 TCP）

### `FATAL: no pg_hba.conf entry for host`

客户端 IP 不在 pg_hba.conf 的允许范围内。查看容器内规则：
```bash
docker exec dev-postgres cat /var/lib/postgresql/data/pg_hba.conf | grep -v "^#" | grep -v "^$"
```

## 认证方法变更（如需降级为 md5）

```bash
# 在容器内修改 pg_hba.conf 后 reload
docker exec dev-postgres sh -c "sed -i 's/scram-sha-256/md5/g' /var/lib/postgresql/data/pg_hba.conf"
docker exec dev-postgres pg_ctl reload -D /var/lib/postgresql/data
```

本地开发可接受，**生产环境不可用 md5**。
