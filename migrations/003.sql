CREATE VIEW title_statistics AS
SELECT t.id AS title_id, t.name, t.kind, t.release_year,
       coalesce(r.rating_count, 0) AS rating_count,
       r.average_score,
       coalesce(f.favorite_count, 0) AS favorite_count,
       coalesce(h.viewer_count, 0) AS viewer_count
FROM titles t
LEFT JOIN (SELECT title_id, count(*) AS rating_count, round(avg(score), 2) AS average_score
           FROM ratings GROUP BY title_id) r ON r.title_id = t.id
LEFT JOIN (SELECT title_id, count(*) AS favorite_count FROM favorites GROUP BY title_id) f ON f.title_id = t.id
LEFT JOIN (SELECT title_id, count(*) AS viewer_count FROM history GROUP BY title_id) h ON h.title_id = t.id;

CREATE VIEW user_activity AS
SELECT u.id AS user_id, u.email,
       coalesce(r.rating_count, 0) AS rating_count,
       coalesce(f.favorite_count, 0) AS favorite_count,
       coalesce(h.watched_count, 0) AS watched_count,
       coalesce(c.collection_count, 0) AS collection_count,
       h.last_watched_at
FROM users u
LEFT JOIN (SELECT user_id, count(*) AS rating_count FROM ratings GROUP BY user_id) r ON r.user_id = u.id
LEFT JOIN (SELECT user_id, count(*) AS favorite_count FROM favorites GROUP BY user_id) f ON f.user_id = u.id
LEFT JOIN (SELECT user_id, count(*) AS watched_count, max(watched_at) AS last_watched_at FROM history GROUP BY user_id) h ON h.user_id = u.id
LEFT JOIN (SELECT user_id, count(*) AS collection_count FROM collections GROUP BY user_id) c ON c.user_id = u.id;

CREATE MATERIALIZED VIEW title_popularity_snapshot AS
SELECT t.id AS title_id, count(r.score) AS rating_count,
       ((coalesce(sum(r.score), 0) + 15.0) / (count(r.score) + 5) - 1) / 4 AS popularity,
       now() AS refreshed_at
FROM titles t LEFT JOIN ratings r ON r.title_id = t.id
GROUP BY t.id;
CREATE UNIQUE INDEX title_popularity_snapshot_pk ON title_popularity_snapshot(title_id);

CREATE TABLE dataset_loads(name text PRIMARY KEY, loaded_at timestamptz DEFAULT now());
CREATE FUNCTION user_genre_profile(uid bigint)
RETURNS TABLE(genre_id bigint, weight bigint) LANGUAGE sql STABLE AS $$
 SELECT tg.genre_id,count(*) FROM ratings r JOIN title_genres tg ON tg.title_id=r.title_id
 WHERE r.user_id=uid AND r.score>=4 GROUP BY tg.genre_id;
$$;

CREATE FUNCTION recommendations(uid bigint,n integer)
RETURNS TABLE(id bigint,name text,matches bigint,average_score numeric) LANGUAGE sql STABLE AS $$
 SELECT t.id,t.name,coalesce(sum(p.weight),0)::bigint AS matches,s.average_score
 FROM titles t JOIN title_statistics s ON s.title_id=t.id
 LEFT JOIN title_genres tg ON tg.title_id=t.id
 LEFT JOIN user_genre_profile(uid) p ON p.genre_id=tg.genre_id
 WHERE t.source_key IS NULL
 AND NOT EXISTS (SELECT FROM history h WHERE h.user_id=uid AND h.title_id=t.id)
 AND NOT EXISTS (SELECT FROM ratings r WHERE r.user_id=uid AND r.title_id=t.id)
 GROUP BY t.id,t.name,s.average_score
 ORDER BY matches DESC,s.average_score DESC NULLS LAST,t.id LIMIT n;
$$;
