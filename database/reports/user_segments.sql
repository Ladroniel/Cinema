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
