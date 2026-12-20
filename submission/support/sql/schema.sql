CREATE EXTENSION IF NOT EXISTS vector WITH SCHEMA public;
CREATE SCHEMA p2;
SET search_path=p2,public;
SET jit=off;
CREATE TABLE film (
    mid int PRIMARY KEY, title text NOT NULL CHECK (btrim(title)<>''), yr int NOT NULL CHECK(yr BETWEEN 1800 AND 2200)
);
CREATE TABLE origin (
    mid int NOT NULL REFERENCES film, src text NOT NULL, external_id text NOT NULL CHECK(external_id<>''),
    PRIMARY KEY (src,external_id), UNIQUE(mid,src)
);
CREATE TABLE alias (mid int REFERENCES film, name text CHECK(btrim(name)<>''), PRIMARY KEY(mid,name));
CREATE TABLE country (name text PRIMARY KEY CHECK(btrim(name)<>''));
CREATE TABLE produced (mid int REFERENCES film, country text REFERENCES country, PRIMARY KEY(mid,country));
CREATE TABLE genre (label text PRIMARY KEY CHECK(btrim(label)<>''));
CREATE TABLE classified (mid int REFERENCES film, label text REFERENCES genre, PRIMARY KEY(mid,label));
CREATE TABLE person (pid text PRIMARY KEY, display_name text);
CREATE TABLE person_alias (pid text REFERENCES person, name text, PRIMARY KEY(pid,name));
CREATE TABLE credit (mid int REFERENCES film, pid text REFERENCES person, role char(1) CHECK(role IN ('D','A')), PRIMARY KEY(mid,pid,role));
CREATE TABLE plot (mid int PRIMARY KEY REFERENCES film, body text NOT NULL CHECK (btrim(body)<>''));
CREATE TABLE embedding (mid int PRIMARY KEY REFERENCES plot, vec vector(768) NOT NULL CHECK (abs(vector_norm(vec)-1)<0.0001));
-- These fixed-size vectors fit on a page. Keep them inline for repeated distance calculations.
ALTER TABLE embedding ALTER COLUMN vec SET STORAGE PLAIN;
CREATE TABLE viewer (uid int PRIMARY KEY, src text NOT NULL, ext text NOT NULL, UNIQUE(src,ext));
CREATE TABLE feedback (uid int REFERENCES viewer, mid int REFERENCES film, sign smallint NOT NULL CHECK (sign IN (-1,0,1)), PRIMARY KEY(uid,mid));
CREATE INDEX ON credit(pid,role,mid);
CREATE INDEX ON produced(country,mid);
CREATE INDEX ON classified(label,mid);
CREATE INDEX ON feedback(mid,sign,uid);
CREATE INDEX ON film(yr,mid);
CREATE VIEW display AS
    SELECT f.mid,f.yr,coalesce((SELECT min(a.name) FROM alias a WHERE a.mid=f.mid AND a.name ~ '[一-鿿]'),f.title) AS title
    FROM film f;
CREATE VIEW added AS SELECT f.* FROM film f WHERE NOT EXISTS (SELECT 1 FROM origin o WHERE o.mid=f.mid AND o.src='filmdb');
CREATE TEMP TABLE st_films (LIKE film INCLUDING CONSTRAINTS);
CREATE TEMP TABLE st_sources (LIKE origin);
CREATE TEMP TABLE st_aliases (LIKE alias);
CREATE TEMP TABLE st_countries (LIKE produced);
CREATE TEMP TABLE st_genres (LIKE classified);
CREATE TEMP TABLE st_people (LIKE person);
CREATE TEMP TABLE st_credits (LIKE credit);
CREATE TEMP TABLE st_plots (LIKE plot);
CREATE TEMP TABLE st_vectors (mid int PRIMARY KEY, digest text NOT NULL, vec vector(768) NOT NULL);
CREATE TEMP TABLE st_ratings (LIKE feedback);
