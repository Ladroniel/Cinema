BEGIN;
CREATE TEMP TABLE genres AS SELECT 1 AS id,'Fixture' AS name;
CREATE TEMP TABLE title_genres AS SELECT 10 AS title_id,1 AS genre_id;
CREATE TEMP TABLE ratings AS SELECT * FROM (VALUES (10,1,5),(10,2,3)) v(title_id,user_id,score);
CREATE TEMP TABLE favorites AS SELECT 10 AS title_id;
CREATE TEMP TABLE history AS SELECT 10 AS title_id;
CREATE TEMP TABLE user_activity AS SELECT * FROM (VALUES
 (10,2,1,0,now()),(0,0,0,0,NULL)) v(rating_count,watched_count,favorite_count,collection_count,last_watched_at);
CREATE TEMP TABLE title_statistics AS SELECT * FROM (VALUES
 (10,'A',2,4.0),(11,'B',5,4.0),(12,'C',1,5.0)) v(title_id,name,rating_count,average_score);
CREATE TEMP TABLE result0 AS
WITH activity AS (
    SELECT g.id, g.name,
           count(DISTINCT tg.title_id) AS titles,
           count(r.score) AS ratings,
           count(DISTINCT r.user_id) AS raters,
           round(avg(r.score), 2) AS mean_score,
           count(r.score) FILTER (WHERE r.score >= 4) AS positive_ratings
    FROM genres g LEFT JOIN title_genres tg ON tg.genre_id = g.id
    LEFT JOIN ratings r ON r.title_id = tg.title_id GROUP BY g.id, g.name
), favorites_by_genre AS (
    SELECT tg.genre_id, count(*) AS favorites FROM favorites f
    JOIN title_genres tg ON tg.title_id = f.title_id GROUP BY tg.genre_id
), views_by_genre AS (
    SELECT tg.genre_id, count(*) AS views FROM history h
    JOIN title_genres tg ON tg.title_id = h.title_id GROUP BY tg.genre_id
)
SELECT a.name AS genre, a.titles, a.ratings, a.raters, a.mean_score,
       round(100.0 * a.positive_ratings / nullif(a.ratings, 0), 2) AS positive_percent,
       coalesce(f.favorites, 0) AS favorites, coalesce(v.views, 0) AS watched_pairs,
       dense_rank() OVER (ORDER BY a.ratings DESC) AS volume_rank
FROM activity a LEFT JOIN favorites_by_genre f ON f.genre_id = a.id
LEFT JOIN views_by_genre v ON v.genre_id = a.id ORDER BY volume_rank, a.name;

CREATE TEMP TABLE result1 AS
WITH segments AS (
    SELECT rating_count,watched_count,favorite_count,collection_count,last_watched_at, CASE WHEN rating_count >= 50 THEN 'power'
                   WHEN rating_count >= 10 THEN 'active'
                   WHEN rating_count > 0 THEN 'occasional' ELSE 'unrated' END AS segment
    FROM user_activity
), summary AS (
    SELECT segment, count(*) AS users, sum(rating_count) AS ratings,
           round(avg(watched_count), 2) AS mean_watched,
           round(avg(favorite_count), 2) AS mean_favorites,
           count(*) FILTER (WHERE last_watched_at >= now() - interval '30 days') AS recent_viewers,
           count(*) FILTER (WHERE collection_count > 0) AS collectors
    FROM segments GROUP BY segment
)
SELECT segment, users, round(100.0 * users / sum(users) OVER (), 2) AS share_percent,
       ratings, mean_watched, mean_favorites,
       round(100.0 * recent_viewers / users, 2) AS recent_viewer_percent,
       round(100.0 * collectors / users, 2) AS collector_percent
FROM summary ORDER BY users DESC, segment;

CREATE TEMP TABLE result2 AS
SELECT title_id,name,rating_count,average_score,dense_rank() OVER (ORDER BY average_score DESC) AS place FROM title_statistics WHERE rating_count>=2 ORDER BY place,title_id LIMIT 10;

DO $$
BEGIN
 IF (SELECT count(*) FROM result0 WHERE ratings=2 AND raters=2 AND mean_score=4 AND positive_percent=50 AND favorites=1 AND watched_pairs=1)<>1 THEN RAISE EXCEPTION 'genres'; END IF;
 IF (SELECT count(*) FROM result1 WHERE segment IN ('active','unrated') AND share_percent=50)<>2 THEN RAISE EXCEPTION 'segments'; END IF;
 IF (SELECT count(*) FROM result2)<>2 OR (SELECT count(*) FROM result2 WHERE place=1 AND title_id IN (10,11))<>2 THEN RAISE EXCEPTION 'ranking'; END IF;
END $$;
ROLLBACK;
SELECT 'analytics OK';
