# dev_env — 本地开发共享基础设施

> **WARNING: 仅限本地开发，不可用于生产环境。** 无 TLS、无网络隔离、密码硬编码在 .env 中。

通过 Docker Compose 一键启动 MySQL 8.0 / PostgreSQL 16 / Redis 7，供多个本地项目共享。

## 快速开始

```bash
# 启动所有服务（后台运行）
docker compose up -d

# 查看服务状态
docker compose ps

# 查看日志
docker compose logs -f            # 全部
docker compose logs -f mysql      # 单服务

# 停止
docker compose down               # 停容器，保留数据
docker compose down -v            # 停容器，清除数据卷（bind mount 数据不受影响）
```

## 默认连接信息

| 服务 | Host | Port | User | Password | Database |
|------|------|------|------|----------|----------|
| MySQL | 127.0.0.1 | 3306 | dev_user | dev_pw_2026 | dev_db |
| PostgreSQL | 127.0.0.1 | 5432 | dev_user | dev_pw_2026 | dev_db |
| Redis | 127.0.0.1 | 6379 | — | dev_redis_pw_2026 | — |

root / superuser 密码见 `.env` 文件。

## 连接方式

- **宿主机项目** → 使用 `127.0.0.1:对应端口`
- **容器内项目**（另一个 docker-compose）→ 使用 `host.docker.internal:对应端口`，并在本项目的 mysql/postgres 服务中添加 `extra_hosts: ["host.docker.internal:host-gateway"]`

## 端口冲突修改

编辑 `.env`，修改对应端口值，然后重启：

```bash
docker compose down && docker compose up -d
```

## 数据备份

```bash
# MySQL 全库备份
docker exec dev-mysql mysqldump -u dev_user -pdev_pw_2026 --all-databases > mysql_backup_$(date +%Y%m%d).sql

# PostgreSQL 全库备份
docker exec dev-postgres pg_dump -U dev_user dev_db > postgres_backup_$(date +%Y%m%d).sql

# 恢复 MySQL
docker exec -i dev-mysql mysql -u dev_user -pdev_pw_2026 < mysql_backup_20260426.sql

# 恢复 PostgreSQL
docker exec -i dev-postgres psql -U dev_user dev_db < postgres_backup_20260426.sql
```

## 数据清理

数据持久化在 `./data/` 目录。如需完全重置：

```bash
docker compose down
rm -rf data/mysql data/postgres data/redis
docker compose up -d
```

## 多项目隔离指南

多个本地项目共用同一套数据库服务时，需要为每个项目创建独立的命名空间，避免数据冲突。

### MySQL：独立 database + 独立 user

```sql
-- 以 root 身份连接
docker exec -it dev-mysql mysql -u root -pdev_root_pw_2026

-- 为项目 A 创建独立库和用户
CREATE DATABASE project_a CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'project_a'@'%' IDENTIFIED BY 'project_a_pw';
GRANT ALL PRIVILEGES ON project_a.* TO 'project_a'@'%';
FLUSH PRIVILEGES;

-- 为项目 B 创建独立库和用户
CREATE DATABASE project_b CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'project_b'@'%' IDENTIFIED BY 'project_b_pw';
GRANT ALL PRIVILEGES ON project_b.* TO 'project_b'@'%';
FLUSH PRIVILEGES;
```

项目 A 的 `.env` 配置：
```
DB_HOST=127.0.0.1
DB_PORT=3306
DB_NAME=project_a
DB_USER=project_a
DB_PASSWORD=project_a_pw
```

### PostgreSQL：独立 database + 独立 role

```sql
-- 以 superuser 身份连接
docker exec -it dev-postgres psql -U dev_user -d dev_db

-- 为项目 A 创建独立库和 role
CREATE ROLE project_a LOGIN PASSWORD 'project_a_pw';
CREATE DATABASE project_a OWNER project_a;

-- 连接到新库，授予 public schema 权限（PG 15+ 需要）
\c project_a
GRANT ALL ON SCHEMA public TO project_a;
GRANT ALL PRIVILEGES ON DATABASE project_a TO project_a;

-- 为项目 B 同理
CREATE ROLE project_b LOGIN PASSWORD 'project_b_pw';
CREATE DATABASE project_b OWNER project_b;
\c project_b
GRANT ALL ON SCHEMA public TO project_b;
GRANT ALL PRIVILEGES ON DATABASE project_b TO project_b;
```

项目 A 的 `.env` 配置：
```
DB_HOST=127.0.0.1
DB_PORT=5432
DB_NAME=project_a
DB_USER=project_a
DB_PASSWORD=project_a_pw
```

### Redis：DB 索引隔离 vs Key 前缀隔离

#### 方案 1：DB 索引隔离

Redis 内置 16 个数据库（DB 0-15），可以为不同项目分配不同索引。

项目 A 使用 DB 1，项目 B 使用 DB 2：

```python
# Python (redis-py)
import redis
r = redis.Redis(host="127.0.0.1", port=6379, password="dev_redis_pw_2026", db=1)
```

```javascript
// Node.js (ioredis)
const Redis = require("ioredis");
const r = new Redis({ host: "127.0.0.1", port: 6379, password: "dev_redis_pw_2026", db: 2 });
```

局限：索引数量固定、`FLUSHALL` 会清除所有 DB、部分 Redis 客户端不支持指定 DB。

#### 方案 2（推荐）：Key 前缀隔离

在应用层为每个项目的 Key 加统一前缀，共享 DB 0：

```python
# Python (redis-py)
import redis
r = redis.Redis(host="127.0.0.1", port=6379, password="dev_redis_pw_2026", db=0)

# 项目 A 使用前缀
r.set("project_a:user:1001", "Alice")

# 项目 B 使用前缀
r.set("project_b:order:5001", "...")
```

```javascript
// Node.js (ioredis) — 使用内置 keyPrefix
const Redis = require("ioredis");
const r = new Redis({
  host: "127.0.0.1",
  port: 6379,
  password: "dev_redis_pw_2026",
  keyPrefix: "project_a:",  // 自动为所有 key 添加前缀
});

r.set("user:1001", "Alice");  // 实际存储 project_a:user:1001
```

推荐前缀法的原因：代码语义更清晰、不依赖 Redis DB 数量限制、便于用 `KEYS project_a:*` 按项目查看/清理。

## 目录结构

```
dev_env/
├── .env                 # 环境变量（密码、端口、时区）
├── docker-compose.yml   # 服务编排
├── .gitignore
├── .claude/skills/      # Claude Code skill
│   └── dev-env-infra.md
├── init/                # 基础设施级初始化脚本（仅首次创建数据库时执行）
│   ├── mysql/           # 容器默认行为修复脚本（不放业务建表）
│   └── postgres/        # 00_grant_public_schema.sql 等
├── data/                # 数据持久化（git 忽略，启动后自动创建）
│   ├── mysql/
│   ├── postgres/
│   └── redis/
└── README.md
```

**init 目录边界**：只放修复容器默认行为的基础设施级脚本（如 PG 15+ public schema 授权）。项目级建表、migration、用户创建由各项目自行管理。

