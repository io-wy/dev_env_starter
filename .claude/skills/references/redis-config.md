# Redis 配置与调试速查

## 当前配置项说明

```yaml
command: >
  redis-server
  --requirepass ${REDIS_PASSWORD}    # 密码认证
  --appendonly yes                    # AOF 持久化
  --maxmemory 256mb                   # 最大内存限制
  --maxmemory-policy allkeys-lru      # 淘汰策略
```

## 各配置项详解

### requirepass

设置连接密码。连接时必须传入密码：

```bash
redis-cli -a dev_redis_pw_2026 ping          # 命令行
```

```python
redis.Redis(host="127.0.0.1", password="dev_redis_pw_2026")
```

```javascript
new Redis({ host: "127.0.0.1", password: "dev_redis_pw_2026" })
```

**常见错误 `NOAUTH Authentication required`**：客户端未传密码或密码错误。

### appendonly（AOF 持久化）

| 模式 | 说明 | 数据安全 | 性能 |
|------|------|----------|------|
| `appendonly yes` (AOF) | 每次写操作追加到 `.aof` 文件 | 高（最多丢 1 秒） | 略低 |
| 默认 (RDB) | 定时快照到 `dump.rdb` | 中（可能丢几分钟） | 高 |

本地开发用 AOF 是因为数据量小，安全性优先。数据持久化在 `./data/redis/` 下。

### maxmemory + maxmemory-policy

`maxmemory 256mb`：Redis 使用超过 256MB 后按策略淘汰旧 key。

淘汰策略：

| 策略 | 说明 | 适用场景 |
|------|------|----------|
| `allkeys-lru` | 所有 key 中淘汰最久未使用的 | **开发环境推荐** |
| `volatile-lru` | 仅淘汰设了 TTL 的 key | 有明确缓存/非缓存区分 |
| `allkeys-random` | 随机淘汰 | 无访问热点 |
| `noeviction` | 不淘汰，写入报错 | 数据不能丢 |

## 常见错误排查

### `NOAUTH Authentication required`

密码未传或错误。验证：
```bash
docker exec dev-redis redis-cli -a dev_redis_pw_2026 ping
# 应返回 PONG
```

### `OOM command not allowed when used memory > 'maxmemory'`

淘汰策略设为 `noeviction` 或策略未匹配到可淘汰的 key。检查：
```bash
docker exec dev-redis redis-cli -a dev_redis_pw_2026 INFO memory | grep used_memory_human
docker exec dev-redis redis-cli -a dev_redis_pw_2026 CONFIG GET maxmemory-policy
```

### 数据丢失

1. 检查 AOF 文件是否存在：`ls -la data/redis/`
2. `appendonly.aof` 存在且有内容 → 重启应恢复
3. 如果 AOF 文件损坏：`docker exec dev-redis redis-check-aof --fix /data/appendonly.aof`

### 容器重启后数据不在

bind mount 路径不对。检查：
```bash
docker inspect dev-redis | grep -A 5 Mounts
```

应看到 `./data/redis` 映射到 `/data`。

## Redis 多项目隔离对比

| 方案 | 做法 | 优点 | 缺点 |
|------|------|------|------|
| **Key 前缀（推荐）** | `myproject:user:1001` | 语义清晰，共享连接，便于按前缀清理 | 代码层约定 |
| DB 索引 | `db=1`, `db=2`（0-15） | 简单，天然隔离 | 仅 16 个 DB，`FLUSHALL` 全清 |

### Key 前缀清理

```bash
# 查看某项目所有 key
docker exec dev-redis redis-cli -a dev_redis_pw_2026 KEYS "project_a:*"

# 删除某项目所有 key（生产慎用！）
docker exec dev-redis redis-cli -a dev_redis_pw_2026 --eval delete-prefix.lua , "project_a:*"
```

简单方式（少量 key）：
```bash
docker exec dev-redis redis-cli -a dev_redis_pw_2026 DEL $(docker exec dev-redis redis-cli -a dev_redis_pw_2026 KEYS "project_a:*" | tr '\r' ' ')
```

## 实用运维命令

```bash
# 查看 Redis 信息
docker exec dev-redis redis-cli -a dev_redis_pw_2026 INFO

# 查看内存使用
docker exec dev-redis redis-cli -a dev_redis_pw_2026 INFO memory

# 查看连接数
docker exec dev-redis redis-cli -a dev_redis_pw_2026 INFO clients

# 实时监控命令（慎用，影响性能）
docker exec dev-redis redis-cli -a dev_redis_pw_2026 MONITOR

# 手动触发持久化
docker exec dev-redis redis-cli -a dev_redis_pw_2026 BGSAVE
```
