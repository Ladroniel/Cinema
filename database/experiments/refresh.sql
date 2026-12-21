REFRESH MATERIALIZED VIEW CONCURRENTLY title_popularity_snapshot;
SELECT max(refreshed_at) AS refreshed_at, count(*) AS titles FROM title_popularity_snapshot;
