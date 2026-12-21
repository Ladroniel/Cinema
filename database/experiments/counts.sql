SELECT 'users' AS entity, count(*) FROM users UNION ALL
SELECT 'titles', count(*) FROM titles UNION ALL
SELECT 'ratings', count(*) FROM ratings UNION ALL
SELECT 'history', count(*) FROM history UNION ALL
SELECT 'favorites', count(*) FROM favorites UNION ALL
SELECT 'collections', count(*) FROM collections UNION ALL
SELECT 'collection_items', count(*) FROM collection_items UNION ALL
SELECT 'rating_audit', count(*) FROM rating_audit;

SELECT count(*) AS synthetic_ratings FROM ratings r JOIN users u ON u.id=r.user_id JOIN titles t ON t.id=r.title_id
WHERE u.email LIKE 'demo-%@example.invalid' AND t.source_key LIKE 'demo-%';
