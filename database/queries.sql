\echo 1. Catalog and genres
SELECT t.id, t.name, t.kind, string_agg(g.name, ', ' ORDER BY g.name) AS genres
FROM titles t JOIN title_genres tg ON tg.title_id = t.id JOIN genres g ON g.id = tg.genre_id
GROUP BY t.id, t.name, t.kind ORDER BY t.id LIMIT 20;

\echo 2. Titles with at least five ratings
SELECT t.name, count(*) AS votes, round(avg(r.score), 2) AS mean_score
FROM ratings r JOIN titles t ON t.id = r.title_id
GROUP BY t.id, t.name HAVING count(*) >= 5
ORDER BY mean_score DESC, votes DESC, t.id LIMIT 20;

\echo 3. Unrated titles
SELECT t.id, t.name FROM titles t
LEFT JOIN ratings r ON r.title_id = t.id
WHERE r.title_id IS NULL ORDER BY t.id LIMIT 20;

\echo 4. Users who rated above their personal average
SELECT u.email, t.name, r.score
FROM ratings r JOIN users u ON u.id = r.user_id JOIN titles t ON t.id = r.title_id
WHERE r.score > (SELECT avg(x.score) FROM ratings x WHERE x.user_id = r.user_id)
ORDER BY u.id, r.score DESC, t.id LIMIT 30;

\echo 5. Genre affinity for a synthetic user
SELECT g.name, p.weight FROM user_genre_profile((SELECT id FROM users WHERE email='demo-0001@example.invalid')) p
JOIN genres g ON g.id = p.genre_id ORDER BY p.weight DESC, g.id;

\echo 6. Genre-specific rankings
WITH ranked AS (
    SELECT g.name AS genre, t.name, s.rating_count, s.average_score,
           dense_rank() OVER (PARTITION BY g.id ORDER BY s.average_score DESC NULLS LAST) AS place
    FROM genres g JOIN title_genres tg ON tg.genre_id = g.id
    JOIN titles t ON t.id = tg.title_id JOIN title_statistics s ON s.title_id = t.id
    WHERE s.rating_count >= 5
)
SELECT * FROM ranked WHERE place <= 3 ORDER BY genre, place, name;

\echo 7. Titles shared by two collections of different users
SELECT a.name AS first_collection, b.name AS second_collection, count(*) AS common_titles
FROM collection_items ai JOIN collection_items bi ON ai.title_id = bi.title_id AND ai.collection_id < bi.collection_id
JOIN collections a ON a.id = ai.collection_id JOIN collections b ON b.id = bi.collection_id
WHERE a.user_id <> b.user_id GROUP BY a.id, b.id, a.name, b.name
HAVING count(*) >= 2 ORDER BY common_titles DESC, a.id, b.id LIMIT 20;

\echo 8. Monthly unique viewers and changes
WITH monthly AS (
    SELECT date_trunc('month', watched_at) AS month, count(DISTINCT user_id) AS viewers
    FROM history GROUP BY 1
), changes AS (
    SELECT month, viewers, lag(viewers) OVER (ORDER BY month) AS previous_viewers FROM monthly
)
SELECT month, viewers, previous_viewers, viewers - previous_viewers AS change
FROM changes ORDER BY month;
