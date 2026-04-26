---
name: dev-env-infra
description: "本地开发共享基础设施（MySQL/PostgreSQL/Redis）的管理与维护 skill。适用于修改 docker-compose 配置、调整服务参数、排查服务异常、扩展新服务、数据备份恢复等场景。仅限本地开发，不可用于生产。"
version: 1.0.0
author: io-wy
tags: [docker, mysql, postgresql, redis, dev-env, infrastructure, local-development]
---

# dev_env — 本地开发基础设施管理

## When to Activate

- 修改 `docker-compose.yml` / `.env` 配置
- 排查 dev_env 服务启动失败、健康检查不通过、端口冲突
- 为新项目添加数据库隔离（独立 database / user / Redis 前缀）
- 执行数据备份、恢复、重置
- 扩展新服务到 dev_env（如 MongoDB、Kafka 等）

## 硬约束（源自 Harness Engineering 实践）

<HARD-RULES>

### R1. 仅限本地开发

本环境 **永远不** 用于生产。以下安全措施 **不** 需要添加：
- TLS/mTLS
- 复杂网络策略
- Vault/Secrets Manager
- 容器安全加固

但以下安全底线 **不可省略**：
- Redis 必须设 `requirepass`
- MySQL/PostgreSQL 非 root 用户必须有独立密码
- `.env` 必须在 `.gitignore` 中

### R2. 改配置前先 Read

任何对 `docker-compose.yml` 或 `.env` 的修改，必须先 Read 当前文件内容，确认现有配置状态后再修改。

**Why**: Harness Engineering 文章指出"配置与实现脱节"是 AI Coding 第 4 号高频问题（严重度 High）。凭记忆修改配置会导致配置漂移。

### R3. 改完后必须验证

修改任何服务配置后，必须执行验证序列：

```bash
# 1. 重新读取配置确认无语法错误
docker compose config

# 2. 重启受影响的服务
docker compose up -d <service>

# 3. 等待健康检查通过（约 30s）
docker compose ps

# 4. 连通性验证
docker exec dev-mysql mysql -u dev_user -pdev_pw_2026 -e "SELECT 1"       # MySQL
docker exec dev-postgres psql -U dev_user -d dev_db -c "SELECT 1"           # PostgreSQL
docker exec dev-redis redis-cli -a dev_redis_pw_2026 ping                    # Redis → PONG
```

**Why**: Harness Engineering 三大核心之一是"反馈"。没有反馈的修改就是盲改。实时反馈能让输出质量提升 2-3 倍。

### R4. 破坏性操作必须确认

以下操作需要向 io-wy 确认后才能执行：
- `docker compose down`（会停止所有服务）
- `rm -rf data/*`（会清除所有持久化数据）
- 修改 `.env` 中的密码（会影响所有连接该服务的项目）
- 修改端口映射（会导致所有项目连接中断）

### R5. 不编造配置项

不确定某个 Docker 镜像的环境变量是否存在时，必须查证后再使用。查证链：
1. `docker run --rm <image> --help` 或查看镜像 Dockerfile
2. Docker Hub 官方文档
3. 标注 `# TODO: verify` 并告知 io-wy

**Why**: Harness Engineering 文章指出"幻觉"（编造不存在的 API/配置）是第 2 号高频问题（严重度 High）。AI 会用自信的语气输出错误配置。

### R6. 改动范围最小化

- 只修改与当前任务直接相关的服务
- 不顺手"优化"无关配置
- 不添加"以后可能用到"的功能

**Why**: "改不全"（局部修改遗忘全局影响）和"不会说我不知道"是 AI Coding 最高风险问题。范围越控制越安全。

</HARD-RULES>

## init 目录边界

`init/mysql/` 和 `init/postgres/` 挂载到容器的 `docker-entrypoint-initdb.d`，**仅在首次创建数据库时执行**（`data/` 为空时）。

| 可以放（基础设施级） | 不要放（项目级） |
|----------------------|------------------|
| 修复容器默认行为的兼容性脚本（如 PG public schema 授权） | 业务建表 / migration |
| 修改全局默认配置的 SQL（字符集、时区） | CREATE DATABASE / USER（按需手动执行） |
| | 业务数据初始化 |

各目录下有 `README.md` 说明边界，新增脚本前先确认是否符合。

## 配置参数速查

所有参数通过 `.env` 注入，`docker-compose.yml` 通过 `${VAR:-default}` 引用：

| 参数 | 默认值 | 用途 |
|------|--------|------|
| `MYSQL_PORT` | 3306 | MySQL 端口映射 |
| `MYSQL_ROOT_PASSWORD` | dev_root_pw_2026 | MySQL root 密码 |
| `MYSQL_DATABASE` | dev_db | MySQL 默认库 |
| `MYSQL_USER` / `MYSQL_PASSWORD` | dev_user / dev_pw_2026 | MySQL 业务用户 |
| `POSTGRES_PORT` | 5432 | PostgreSQL 端口映射 |
| `POSTGRES_DB` | dev_db | PostgreSQL 默认库 |
| `POSTGRES_USER` / `POSTGRES_PASSWORD` | dev_user / dev_pw_2026 | PostgreSQL 用户 |
| `REDIS_PORT` | 6379 | Redis 端口映射 |
| `REDIS_PASSWORD` | dev_redis_pw_2026 | Redis 密码 |
| `TZ` | Asia/Shanghai | 时区 |

## 多项目隔离指南

### MySQL — 独立 database + 独立 user

```sql
-- 以 root 连接
docker exec -it dev-mysql mysql -u root -pdev_root_pw_2026

CREATE DATABASE <project> CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER '<project>'@'%' IDENTIFIED BY '<project>_pw';
GRANT ALL PRIVILEGES ON <project>.* TO '<project>'@'%';
FLUSH PRIVILEGES;
```

项目 `.env` 指向 `127.0.0.1:3306`，容器内项目改用 `host.docker.internal:3306`。

### PostgreSQL — 独立 database + 独立 role

```sql
-- 以 superuser 连接
docker exec -it dev-postgres psql -U dev_user -d dev_db

CREATE ROLE <project> LOGIN PASSWORD '<project>_pw';
CREATE DATABASE <project> OWNER <project>;

-- PG 15+ 需要额外授权 public schema
\c <project>
GRANT ALL ON SCHEMA public TO <project>;
GRANT ALL PRIVILEGES ON DATABASE <project> TO <project>;
```

**注意**: PG 15+ 默认不再为 public schema 授予 CREATE 权限，必须手动 GRANT。

### Redis — Key 前缀隔离（推荐）

```python
# Python — 使用 keyPrefix
import redis
r = redis.Redis(host="127.0.0.1", port=6379, password="dev_redis_pw_2026", decode_responses=True)
r.set("myproject:user:1001", "Alice")  # 手动前缀
```

```javascript
// Node.js (ioredis) — 自动前缀
const Redis = require("ioredis");
const r = new Redis({
  host: "127.0.0.1", port: 6379,
  password: "dev_redis_pw_2026",
  keyPrefix: "myproject:",
});
r.set("user:1001", "Alice");  // 存储为 myproject:user:1001
```

推荐前缀法：语义清晰、不依赖 DB 数量限制、便于 `KEYS myproject:*` 按项目清理。

备选 DB 索引隔离（`db=1`, `db=2`）：适合简单场景，但 `FLUSHALL` 会清除所有 DB。

## 常见操作

### 启停

```bash
docker compose up -d                    # 启动全部（后台）
docker compose up -d mysql              # 只启动 MySQL
docker compose down                     # 停止，保留数据
docker compose down -v                  # 停止，清除命名卷（bind mount 不受影响）
docker compose logs -f <service>        # 跟踪日志
```

### 数据备份与恢复

```bash
# MySQL
docker exec dev-mysql mysqldump -u dev_user -pdev_pw_2026 --all-databases > backup.sql
docker exec -i dev-mysql mysql -u dev_user -pdev_pw_2026 < backup.sql

# PostgreSQL
docker exec dev-postgres pg_dump -U dev_user dev_db > backup.sql
docker exec -i dev-postgres psql -U dev_user dev_db < backup.sql

# Redis（AOF 方式）
docker exec dev-redis redis-cli -a dev_redis_pw_2026 BGSAVE
docker cp dev-redis:/data/dump.rdb ./backup.rdb
```

### 完全重置

```bash
docker compose down
rm -rf data/mysql data/postgres data/redis
docker compose up -d
# 等待 30s 后验证健康状态
docker compose ps
```

### 端口冲突

编辑 `.env` 修改对应端口，然后 `docker compose down && docker compose up -d`。

## 扩展新服务清单

添加新服务到 `docker-compose.yml` 时，必须包含：

- [ ] `.env` 中添加所有密码/端口变量（含强默认值）
- [ ] `restart: unless-stopped`
- [ ] 健康检查（`healthcheck`）
- [ ] bind mount 持久化到 `./data/<service>/`
- [ ] `README.md` 更新：连接信息表、隔离指南、备份命令
- [ ] `.gitignore` 无需修改（已忽略 `data/`）

## 常见问题排查

| 症状 | 可能原因 | 排查命令 |
|------|----------|----------|
| 服务启动后立即退出 | 端口被占用 / 权限问题 | `docker compose logs <service>` |
| 健康检查一直 unhealthy | 服务初始化未完成 / 密码错误 | `docker compose logs <service>` 查看错误日志 |
| MySQL 连接被拒 | `default_authentication_plugin` 问题 | 检查 MySQL 8.0 是否用了 caching_sha2_password |
| PG public schema 权限错误 | PG 15+ 默认权限收紧 | 手动 `GRANT ALL ON SCHEMA public TO <user>` |
| Redis NOAUTH | 客户端未传密码 | 确认连接时传入 `password` 参数 |
| 数据丢失 | bind mount 路径错误 / 执行了 `down -v` | 检查 `data/` 目录是否为空 |
| init 脚本未执行 | 容器已初始化过（init 只在首次运行） | 删除 `data/` 对应目录重新初始化 |

## 设计原则（源自三篇文章总结）

1. **约束 > 期望** — "写高质量代码"不如"禁止裸 new，必须 unique_ptr"。结构化约束比模糊期望更有效
2. **反馈闭环** — 每次修改必须有验证。没有反馈的修改就是盲改
3. **最小改动** — 只改与当前任务相关的部分，不顺手"优化"
4. **配置即真相** — 先 Read 再改，避免配置与实现脱节
5. **诚实兜底** — 不确定就说不确定，不编造配置项
6. **质量门禁** — 改配置 → 验证语法 → 重启 → 健康检查 → 连通性测试，不可跳过
7. **知识沉淀** — 踩过的坑写进本文档的"常见问题排查"，形成项目记忆

## References 调试资料

遇到问题时按主题查阅，不需要全部读完：

| 文件 | 内容 | 什么时候看 |
|------|------|-----------|
| [references/pg-auth.md](references/pg-auth.md) | pg_hba.conf 认证方法、scram-sha-256、常见认证错误 | PG 连接被拒、密码认证失败 |
| [references/pg-permissions.md](references/pg-permissions.md) | PG 权限层级、PG 15+ public schema 变更、GRANT 操作 | 权限 denied、多项目隔离 |
| [references/mysql-auth.md](references/mysql-auth.md) | MySQL 8.0 认证插件、JDBC 参数、用户创建 | MySQL 连接被拒、驱动不兼容 |
| [references/redis-config.md](references/redis-config.md) | Redis 配置项详解、淘汰策略、持久化机制 | Redis NOAUTH、OOM、数据丢失 |
| [references/docker-compose.md](references/docker-compose.md) | Compose 语法、healthcheck、bind mount、init 机制 | 配置修改后不生效、端口冲突 |
| [references/connection-strings.md](references/connection-strings.md) | 各语言连接串写法（Python/Node/Go/Java） | 新项目接入、连接串格式不确定 |
