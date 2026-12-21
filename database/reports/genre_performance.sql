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
