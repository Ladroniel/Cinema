INSERT INTO users(email) VALUES ('anna@example.org'),('ivan@example.org'),('olga@example.org'),('max@example.org'),('kate@example.org');
INSERT INTO titles(name,kind,release_year) VALUES
 ('Gravity','movie',2013),('Knives Out','movie',2019),('The Truman Show','movie',1998),
 ('Dune','movie',2021),('The Mask','movie',1994),('The Prestige','movie',2006);
INSERT INTO title_genres VALUES (9,2),(9,4),(10,3),(10,4),(11,1),(11,3),(12,2),(12,5),(13,3),(14,1),(14,4);
INSERT INTO ratings(user_id,title_id,score) VALUES
 (1,1,5),(1,6,5),(2,4,5),(2,13,4),
 (4,12,5),(4,5,4),(4,8,4),(4,10,5),(4,11,3),(4,14,5),
 (5,12,4),(5,5,4),(5,8,5),(5,10,3),(5,11,4),(5,14,5);
INSERT INTO history(user_id,title_id) SELECT user_id,title_id FROM ratings;
INSERT INTO favorites(user_id,title_id) VALUES (1,1),(2,4);
REFRESH MATERIALIZED VIEW title_popularity_snapshot;
