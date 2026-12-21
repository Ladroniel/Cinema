SELECT title_id,name,rating_count,average_score,dense_rank() OVER (ORDER BY average_score DESC) AS place FROM title_statistics WHERE rating_count>=2 ORDER BY place,title_id LIMIT 10;
