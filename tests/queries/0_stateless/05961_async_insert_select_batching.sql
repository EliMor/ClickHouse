-- Small `INSERT ... SELECT` queries that differ only in the SELECT share one async insert queue entry.

DROP TABLE IF EXISTS t_async_insert_select_batching;
CREATE TABLE t_async_insert_select_batching (n UInt64) ENGINE = MergeTree ORDER BY n;

SET async_insert = 1;
SET async_insert_select_as_async_insert = 1;
SET wait_for_async_insert = 0;
SET async_insert_use_adaptive_busy_timeout = 0;
SET async_insert_busy_timeout_max_ms = 10000000;

INSERT INTO t_async_insert_select_batching SELECT number FROM numbers(1);
INSERT INTO t_async_insert_select_batching SELECT number + 1 FROM numbers(1);
INSERT INTO t_async_insert_select_batching SELECT 10 AS n;

SELECT length(entries.query_id), query NOT ILIKE '%SELECT%' FROM system.asynchronous_inserts
WHERE database = currentDatabase() AND table = 't_async_insert_select_batching';

SYSTEM FLUSH ASYNC INSERT QUEUE t_async_insert_select_batching;

SELECT groupArray(n) FROM (SELECT n FROM t_async_insert_select_batching ORDER BY n);

DROP TABLE t_async_insert_select_batching;
