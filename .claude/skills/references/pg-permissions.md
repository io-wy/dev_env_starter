# PostgreSQL 权限模型速查

## 权限层级（从大到小）

```
Cluster → Database → Schema → Table/Sequence/Function
```

每层独立授权，上层权限 **不** 自动传递到下层（除了 database 的 CONNECT 不代表能访问 schema）。

## 核心概念

| 概念 | 说明 |
|------|------|
| `role` | PG 中用户和角色统一为 role，`LOGIN` 属性决定能否登录 |
| `superuser` | 绕过所有权限检查，`POSTGRES_USER` 创建的用户即为 superuser |
| `OWNER` | 对象拥有者，拥有该对象的所有权限 |
| `PUBLIC` | 预定义角色，代表所有用户 |

## PG 15+ public schema 变更

PG 15 之前：所有用户默认对 `public` schema 有 CREATE 权限。
PG 15+：**撤销了 PUBLIC 对 public schema 的 CREATE 权限**。

影响：新创建的 role 连接到数据库后，无法在 public schema 下建表。

修复（已通过 init 脚本自动执行）：
```sql
GRANT ALL ON SCHEMA public TO PUBLIC;
```

但如果为项目创建独立 database，需要在新库内手动执行：
```sql
\c <project_db>
GRANT ALL ON SCHEMA public TO <project_role>;
```

## 多项目隔离的标准操作

```sql
-- 1. 创建 role（可登录）
CREATE ROLE project_a LOGIN PASSWORD 'project_a_pw';

-- 2. 创建 database 并指定 owner
CREATE DATABASE project_a OWNER project_a;

-- 3. 连接到新库，授权 schema
\c project_a
GRANT ALL ON SCHEMA public TO project_a;

-- 4. 授权 database 级别（可选，允许连接）
GRANT CONNECT ON DATABASE project_a TO project_a;

-- 5. 验证
\c project_a project_a
CREATE TABLE test (id int);  -- 应该成功
DROP TABLE test;
```

## 常见权限错误

### `permission denied for schema public`

原因：PG 15+ 未授权 public schema 的 CREATE 权限。
修复：`GRANT ALL ON SCHEMA public TO <role>;`

### `permission denied for database xxx`

原因：缺少 CONNECT 权限。
修复：`GRANT CONNECT ON DATABASE xxx TO <role>;`

### `must be owner of table xxx`

原因：role 不是表/sequence 的 owner。
修复：`ALTER TABLE xxx OWNER TO <role>;` 或用 superuser 授权。

### `cannot drop database because it is being accessed by other users`

```sql
-- 查看谁在连
SELECT pid, usename, application_name, client_addr FROM pg_stat_activity WHERE datname = 'xxx';
-- 断开连接
SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = 'xxx' AND pid <> pg_backend_pid();
```

## 权限查看命令

```sql
\l                          -- 列出所有数据库及权限
\dn+                        -- 列出所有 schema 及权限
\dp                         -- 列出表/视图的权限
\du                         -- 列出所有 role
SELECT * FROM pg_roles;     -- role 详细信息
```
