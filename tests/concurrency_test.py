"""Run from the project directory. The API container already has psycopg."""

import subprocess
from pathlib import Path


def experiment():
    import psycopg
    import uuid
    from psycopg.errors import LockNotAvailable

    def score(db):
        return db.execute(
            "SELECT score FROM ratings WHERE user_id=%s AND title_id=%s", key
        ).fetchone()[0]

    def rate(db, value):
        db.execute("SELECT id FROM titles WHERE id=%s FOR KEY SHARE", (tid,))
        db.execute(
            """INSERT INTO ratings(user_id,title_id,score) VALUES (%s,%s,%s)
                      ON CONFLICT(user_id,title_id) DO UPDATE SET score=excluded.score""",
            (*key, value),
        )
        db.execute(
            "INSERT INTO history(user_id,title_id) VALUES (%s,%s) ON CONFLICT DO NOTHING",
            key,
        )

    with psycopg.connect(autocommit=True) as a, psycopg.connect(autocommit=True) as b:
        print("PostgreSQL sessions:", a.info.backend_pid, b.info.backend_pid)
        assert a.info.backend_pid != b.info.backend_pid
        tid = a.execute(
            "INSERT INTO titles(name,kind,release_year) VALUES (%s,'movie',2000) RETURNING id",
            ("Test " + uuid.uuid4().hex,),
        ).fetchone()[0]
        key = (1, tid)
        try:
            with a.transaction():
                rate(a, 3)
            with a.transaction():
                rate(a, 5)
                # Пока A держит строку, проверяем также реальный ответ сервера.
                from urllib.request import Request, urlopen
                from urllib.error import HTTPError

                request = Request(
                    f"http://127.0.0.1:8080/titles/{tid}/rating?user_id=1",
                    data=b'{"score":2}',
                    method="PUT",
                    headers={"Content-Type": "application/json"},
                )
                try:
                    with urlopen(request, timeout=10):
                        raise AssertionError("Expected HTTP 409")
                except HTTPError as error:
                    assert error.code == 409, error.code
                    print("API conflict: HTTP 409 OK")
                assert score(b) == 3
                try:
                    with b.transaction():
                        b.execute("SET LOCAL lock_timeout='750ms'")
                        rate(b, 1)
                except LockNotAvailable as err:
                    print("B: conflict", err.sqlstate, "rollback OK")
                else:
                    raise AssertionError("Expected a lock timeout")
                assert score(b) == 3
            assert score(b) == 5
            assert (
                b.execute(
                    "SELECT count(*) FROM history WHERE user_id=%s AND title_id=%s", key
                ).fetchone()[0]
                == 1
            )
            print("A: commit OK, score=5, history rows=1")
            for level, old, new, expected in [
                ("READ COMMITTED", 5, 4, 4),
                ("REPEATABLE READ", 4, 2, 4),
            ]:
                with a.transaction():
                    a.execute("SET TRANSACTION ISOLATION LEVEL " + level)
                    first = score(a)
                    with b.transaction():
                        rate(b, new)
                    second = score(a)
                    assert (first, second) == (old, expected)
                final = score(a)
                print(level, first, "->", second, "after commit:", final)
                assert final == new
        finally:
            a.execute("DELETE FROM titles WHERE id=%s", (tid,))
    print("Concurrency OK")


if __name__ == "__main__":
    import sys

    if "--local" in sys.argv:
        experiment()
    else:
        subprocess.run(
            ["docker", "compose", "exec", "-T", "api", "python", "-", "--local"],
            input=Path(__file__).read_bytes(),
            check=True,
        )
