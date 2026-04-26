# MySQL 认证机制速查

## 认证插件

MySQL 8.0 默认使用 `caching_sha2_password`，与旧版 `mysql_native_password` 不兼容。

| 插件 | 默认版本 | 加密方式 | 兼容性 |
|------|----------|----------|--------|
| `caching_sha2_password` | MySQL 8.0+ | SHA-256 + 缓存 | 部分旧驱动不支持 |
| `mysql_native_password` | MySQL 5.7 及以下 | SHA-1 | 广泛兼容 |

## 常见错误排查

### `Access denied for user 'dev_user'@'%' (using password: YES)`

检查链：
1. 确认密码正确：`docker exec dev-mysql mysql -u dev_user -pdev_pw_2026 -e "SELECT 1"`
2. 确认用户存在及认证插件：`docker exec dev-mysql mysql -u root -pdev_root_pw_2026 -e "SELECT user, host, plugin FROM mysql.user WHERE user='dev_user';"`
3. 确认权限范围：`docker exec dev-mysql mysql -u root -pdev_root_pw_2026 -e "SHOW GRANTS FOR 'dev_user'@'%';"`
4. `.env` 值不要加引号，密码前后不要有空格

### `Access denied ... (using password: NO)`

客户端没有传密码。常见于连接串格式错误或密码参数遗漏。

### `Authentication plugin 'caching_sha2_password' cannot be loaded`

客户端驱动不支持 SHA-256 认证。两种修复：

```sql
-- 方案 A：为特定用户切换认证插件（推荐）
ALTER USER 'dev_user'@'%' IDENTIFIED WITH mysql_native_password BY 'dev_pw_2026';
FLUSH PRIVILEGES;

-- 方案 B：修改全局默认（影响所有新创建的用户）
-- 在 docker-compose.yml 的 command 中添加：
-- command: --default-authentication-plugin=mysql_native_password
```

### `Host 'xxx' is not allowed to connect to this MySQL server`

用户没有从该 IP 连接的权限。检查 `mysql.user` 中该用户的 `host` 字段：
- `'dev_user'@'%'` — 允许所有 IP
- `'dev_user'@'localhost'` — 仅允许本地

修复：
```sql
CREATE USER 'dev_user'@'%' IDENTIFIED BY 'dev_pw_2026';
GRANT ALL PRIVILEGES ON *.* TO 'dev_user'@'%';
FLUSH PRIVILEGES;
```

### `Public Key Retrieval is not allowed`

MySQL 8.0 + `caching_sha2_password` + SSL 未启用时，部分 JDBC 驱动报此错误。

连接串添加 `allowPublicKeyRetrieval=true`：
```
jdbc:mysql://127.0.0.1:3306/dev_db?allowPublicKeyRetrieval=true&useSSL=false
```

## 连接方式对认证的影响

| 方式 | 认证路径 | 说明 |
|------|----------|------|
| `docker exec dev-mysql mysql -u dev_user -p...` | TCP localhost | 标准认证流程 |
| `docker exec dev-mysql mysql -u root` | 无密码（socket） | root 有 `auth_socket` 或 `trust` |
| 宿主机 `127.0.0.1:3306` | TCP + `caching_sha2_password` | 需要密码，走 SHA-256 |

## 创建新用户的标准操作

```sql
CREATE DATABASE project_a CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'project_a'@'%' IDENTIFIED BY 'project_a_pw';
GRANT ALL PRIVILEGES ON project_a.* TO 'project_a'@'%';
FLUSH PRIVILEGES;
```

验证：
```sql
SHOW GRANTS FOR 'project_a'@'%';
```
