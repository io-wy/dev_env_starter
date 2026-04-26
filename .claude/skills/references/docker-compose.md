# Docker Compose 语法要点速查

## 版本

当前使用 Compose V2（`docker compose`），**不需要** `version:` 字段。已废弃。

## 环境变量插值

```yaml
ports:
  - "${MYSQL_PORT:-3306}:3306"        # 使用 .env 值，缺省用 3306
```

- `${VAR}` — 直接引用
- `${VAR:-default}` — 引用，不存在时用 default
- `${VAR:=default}` — 引用，不存在时设置并使用 default

**注意**：`.env` 文件中值不要加引号（`MYSQL_PORT=3306`，不是 `MYSQL_PORT="3306"`）。Docker Compose 会把引号当成值的一部分。

## healthcheck 语法

```yaml
healthcheck:
  test: ["CMD", "command", "arg1", "arg2"]    # exec 形式（推荐）
  # 或
  test: ["CMD-SHELL", "command arg1 && command2"]  # shell 形式
  interval: 10s       # 每隔多久检查一次
  timeout: 5s         # 单次检查超时
  retries: 5          # 连续失败多少次算 unhealthy
  start_period: 30s   # 容器启动后多久开始检查（给初始化留时间）
```

状态流转：`starting` →（start_period 后）→ `healthy` / `unhealthy`

查看健康状态：
```bash
docker compose ps                    # STATUS 列显示 (healthy)
docker inspect dev-mysql | jq '.[0].State.Health'   # 详细健康检查历史
```

## bind mount vs volume

| 类型 | 语法 | 数据位置 | 适用场景 |
|------|------|----------|----------|
| bind mount | `./data/mysql:/var/lib/mysql` | 项目目录下 | **本地开发推荐**，方便查看/清理 |
| named volume | `mysql_data:/var/lib/mysql` | Docker 管理目录 | 生产环境 |

bind mount 特点：
- 宿主机目录不存在时会 **自动创建**（以 root 用户）
- 可以直接在宿主机 `ls data/mysql/` 查看文件
- `docker compose down` **不会删除** bind mount 数据
- `docker compose down -v` 只删除 named volume，**不影响** bind mount

## docker-entrypoint-initdb.d

MySQL 和 PostgreSQL 官方镜像的初始化机制：

- 挂载到 `/docker-entrypoint-initdb.d/` 的 `.sql` / `.sh` 文件
- **仅在数据目录为空时执行**（首次启动或完全重置后）
- 按文件名 **字典序** 执行
- 适合放基础设施级修复脚本，**不适合**放业务 migration

```yaml
volumes:
  - ./init/postgres:/docker-entrypoint-initdb.d   # init 脚本挂载
  - ./data/postgres:/var/lib/postgresql/data       # 数据持久化
```

重置后重新执行 init：
```bash
docker compose down
rm -rf data/postgres
docker compose up -d postgres
```

## restart 策略

| 策略 | 行为 |
|------|------|
| `no` | 不自动重启（默认） |
| `always` | 总是重启，包括手动停止后（daemon 重启时） |
| `unless-stopped` | 除非手动停止，否则总是重启 | **本地开发推荐** |
| `on-failure` | 仅非零退出码时重启 |

## 常用命令

```bash
docker compose config                    # 验证 yaml 语法，显示完整配置
docker compose config --services         # 列出所有服务名
docker compose up -d                     # 后台启动全部
docker compose up -d --force-recreate    # 强制重建容器（配置变更后）
docker compose down                      # 停止并删除容器
docker compose down -v                   # 同时删除 named volume
docker compose logs -f <service>         # 跟踪日志
docker compose exec <service> sh         # 进入容器
docker compose ps                        # 查看状态（含健康检查）
docker compose pull                      # 拉取最新镜像
```

## 常见问题

### 修改 .env 后不生效

`docker compose up -d` 不会自动重建已运行的容器。需要：
```bash
docker compose up -d --force-recreate
```

### 端口冲突 `port is already allocated`

```bash
# 查看谁占用了端口
netstat -ano | findstr :3306     # Windows
# 或
lsof -i :3306                    # macOS/Linux
```

然后修改 `.env` 中的端口或停止占用进程。

### 容器立即退出

```bash
docker compose logs <service>     # 查看退出原因
docker compose up <service>       # 前台运行，直接看输出
```

### 镜像拉不下来

```bash
# 检查 Docker 网络 / 镜像源
docker pull postgres:16-alpine
# 国内环境可能需要配置镜像加速器
```
