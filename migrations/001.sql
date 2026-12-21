CREATE TABLE users (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    email text NOT NULL UNIQUE,
    created_at timestamptz NOT NULL DEFAULT now()
);


CREATE TABLE titles (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL,
    kind text NOT NULL CHECK (kind IN ('movie', 'series')),
    release_year integer CHECK (release_year BETWEEN 1888 AND 2100),
    description text NOT NULL DEFAULT ''
);

CREATE TABLE genres (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL UNIQUE
);

CREATE TABLE title_genres (
    title_id bigint REFERENCES titles(id) ON DELETE CASCADE,
    genre_id bigint REFERENCES genres(id) ON DELETE CASCADE,
    PRIMARY KEY (title_id, genre_id)
);

CREATE TABLE ratings (
    user_id bigint REFERENCES users(id) ON DELETE CASCADE,
    title_id bigint REFERENCES titles(id) ON DELETE CASCADE,
    score integer NOT NULL CHECK (score BETWEEN 1 AND 5),
    PRIMARY KEY (user_id, title_id)
);

CREATE TABLE favorites (
    user_id bigint REFERENCES users(id) ON DELETE CASCADE,
    title_id bigint REFERENCES titles(id) ON DELETE CASCADE,
    PRIMARY KEY (user_id, title_id)
);

CREATE TABLE history (
    user_id bigint REFERENCES users(id) ON DELETE CASCADE,
    title_id bigint REFERENCES titles(id) ON DELETE CASCADE,
    watched_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, title_id)
);

CREATE TABLE collections (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id bigint NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    name text NOT NULL,
    UNIQUE (user_id, name)
);

CREATE TABLE collection_items (
    collection_id bigint REFERENCES collections(id) ON DELETE CASCADE,
    title_id bigint REFERENCES titles(id) ON DELETE CASCADE,
    PRIMARY KEY (collection_id, title_id)
);

CREATE INDEX ratings_title_idx ON ratings(title_id);
CREATE INDEX title_genres_genre_idx ON title_genres(genre_id);

INSERT INTO genres(name) VALUES ('Drama'), ('Science fiction'), ('Comedy'), ('Thriller'), ('Adventure');
INSERT INTO titles(name, kind, release_year) VALUES
    ('Interstellar', 'movie', 2014), ('Arrival', 'movie', 2016),
    ('Dark', 'series', 2017), ('The Office', 'series', 2005),
    ('Inception', 'movie', 2010), ('The Martian', 'movie', 2015),
    ('Severance', 'series', 2022), ('The Grand Budapest Hotel', 'movie', 2014);
INSERT INTO title_genres VALUES
    (1,2), (1,5), (2,2), (2,1), (3,2), (3,4), (4,3),
    (5,2), (5,4), (6,2), (6,5), (7,4), (7,2), (8,3), (8,1);
