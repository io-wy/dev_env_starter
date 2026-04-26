-- PG 15+ 默认不再为 public schema 授予 CREATE 权限
-- 此脚本恢复 PG 14 及之前的行为，方便本地开发
-- 仅在首次初始化（data 目录为空）时由容器自动执行
GRANT ALL ON SCHEMA public TO PUBLIC;
