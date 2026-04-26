# 连接串格式速查

## 连接地址规则

- **宿主机项目**：`127.0.0.1:对应端口`
- **容器内项目**（另一个 docker-compose）：`host.docker.internal:对应端口`
  - 需在项目 docker-compose.yml 中添加：`extra_hosts: ["host.docker.internal:host-gateway"]`

## MySQL

### 连接串格式

```
mysql://<user>:<password>@<host>:<port>/<database>
```

### 各语言示例

```python
# Python (pymysql)
import pymysql
conn = pymysql.connect(host="127.0.0.1", port=3306, user="dev_user", password="dev_pw_2026", database="dev_db")

# Python (mysql-connector-python)
import mysql.connector
conn = mysql.connector.connect(host="127.0.0.1", port=3306, user="dev_user", password="dev_pw_2026", database="dev_db")

# Python (SQLAlchemy)
from sqlalchemy import create_engine
engine = create_engine("mysql+pymysql://dev_user:dev_pw_2026@127.0.0.1:3306/dev_db")
```

```javascript
// Node.js (mysql2)
const mysql = require("mysql2/promise");
const conn = await mysql.createConnection({
  host: "127.0.0.1", port: 3306,
  user: "dev_user", password: "dev_pw_2026", database: "dev_db"
});

// Node.js (Sequelize)
const { Sequelize } = require("sequelize");
const sequelize = new Sequelize("dev_db", "dev_user", "dev_pw_2026", {
  host: "127.0.0.1", port: 3306, dialect: "mysql"
});
```

```go
// Go (database/sql + go-sql-driver)
db, err := sql.Open("mysql", "dev_user:dev_pw_2026@tcp(127.0.0.1:3306)/dev_db?parseTime=true")
```

```java
// Java (JDBC)
String url = "jdbc:mysql://127.0.0.1:3306/dev_db?allowPublicKeyRetrieval=true&useSSL=false";
Connection conn = DriverManager.getConnection(url, "dev_user", "dev_pw_2026");
```

### MySQL 8.0 注意事项

- JDBC 驱动需要 `allowPublicKeyRetrieval=true`（首次 SHA-256 认证时）
- 不用 SSL 时加 `useSSL=false`
- URL encode 特殊字符：`@` → `%40`，`#` → `%23`，`/` → `%2F`

## PostgreSQL

### 连接串格式

```
postgresql://<user>:<password>@<host>:<port>/<database>
```

### 各语言示例

```python
# Python (psycopg2)
import psycopg2
conn = psycopg2.connect(host="127.0.0.1", port=5432, user="dev_user", password="dev_pw_2026", dbname="dev_db")

# Python (SQLAlchemy)
from sqlalchemy import create_engine
engine = create_engine("postgresql://dev_user:dev_pw_2026@127.0.0.1:5432/dev_db")

# Python (asyncpg)
import asyncpg
conn = await asyncpg.connect("postgresql://dev_user:dev_pw_2026@127.0.0.1:5432/dev_db")
```

```javascript
// Node.js (pg)
const { Pool } = require("pg");
const pool = new Pool({
  host: "127.0.0.1", port: 5432,
  user: "dev_user", password: "dev_pw_2026", database: "dev_db"
});

// Node.js (Prisma)
// schema.prisma
// datasource db {
//   provider = "postgresql"
//   url      = "postgresql://dev_user:dev_pw_2026@127.0.0.1:5432/dev_db"
// }

// Node.js (Sequelize)
const { Sequelize } = require("sequelize");
const sequelize = new Sequelize("dev_db", "dev_user", "dev_pw_2026", {
  host: "127.0.0.1", port: 5432, dialect: "postgres"
});
```

```go
// Go (database/sql + pgx)
db, err := sql.Open("pgx", "postgres://dev_user:dev_pw_2026@127.0.0.1:5432/dev_db")
```

```java
// Java (JDBC)
String url = "jdbc:postgresql://127.0.0.1:5432/dev_db";
Connection conn = DriverManager.getConnection(url, "dev_user", "dev_pw_2026");
```

### PostgreSQL 注意事项

- 用 `127.0.0.1` 不要用 `localhost`（部分驱动对 localhost 走 Unix socket，容器外不存在该 socket）
- URL encode 特殊字符同 MySQL

## Redis

### 连接串格式

```
redis://:<password>@<host>:<port>/<db>
```

注意密码前有冒号（`:password`，因为 Redis 没有用户名）。

### 各语言示例

```python
# Python (redis-py)
import redis
r = redis.Redis(host="127.0.0.1", port=6379, password="dev_redis_pw_2026", db=0)
# 或 URL 方式
r = redis.from_url("redis://:dev_redis_pw_2026@127.0.0.1:6379/0")
```

```javascript
// Node.js (ioredis)
const Redis = require("ioredis");
const r = new Redis({ host: "127.0.0.1", port: 6379, password: "dev_redis_pw_2026" });
// 或 URL 方式
const r = new Redis("redis://:dev_redis_pw_2026@127.0.0.1:6379/0");

// 带 key 前缀
const r = new Redis({ host: "127.0.0.1", port: 6379, password: "dev_redis_pw_2026", keyPrefix: "myproject:" });
```

```go
// Go (go-redis)
import "github.com/redis/go-redis/v9"
rdb := redis.NewClient(&redis.Options{
    Addr:     "127.0.0.1:6379",
    Password: "dev_redis_pw_2026",
    DB:       0,
})
```

```java
// Java (Jedis)
Jedis jedis = new Jedis("127.0.0.1", 6379);
jedis.auth("dev_redis_pw_2026");
```

### Redis 注意事项

- URL 中密码前必须有冒号：`redis://:password@host:port/db`
- `db` 参数默认为 0，范围 0-15
- key 前缀隔离推荐在代码层实现（见 SKILL 隔离指南）
