from pathlib import Path as File
from typing import Annotated, Literal
import psycopg
from psycopg.rows import dict_row
from fastapi import FastAPI, HTTPException, Depends, Path, Query
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel, ConfigDict, Field, StringConstraints

app = FastAPI(
    title="Рекомендации фильмов",
    description="Зрители 1 — фантастика, 2 — комедии, 3 — без оценок. Локальная учебная база.",
)
ID = Annotated[int, Field(gt=0, le=2**63 - 1)]
Name = Annotated[
    str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)
]


class Body(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)


class TitleBody(Body):
    name: Name
    kind: Literal["movie", "series"]
    release_year: int = Field(ge=1888, le=2100)
    description: str = Field(default="", max_length=5000)
    genre_ids: list[ID] = Field(default_factory=list, max_length=20)


class CollectionBody(Body):
    name: Name
    titles: list[ID] = Field(default_factory=list, max_length=100)


class RatingBody(Body):
    score: int = Field(ge=1, le=5)


@app.exception_handler(RequestValidationError)
async def invalid(request, exc):
    return JSONResponse(
        {
            "error": "Проверьте параметры запроса",
            "field": str(exc.errors()[0]["loc"][-1]),
        },
        400,
    )


@app.exception_handler(psycopg.Error)
async def failure(request, exc):
    state = exc.sqlstate or ""
    rules = {
        "release_year_rating": "Нельзя оценить фильм до года выхода или перенести оценённый фильм на будущий год",
        "future_watch": "Дата просмотра не может быть в будущем",
        "collection_limit": "В подборке может быть максимум 100 фильмов",
        "collections_user_id_name_key": "Подборка с таким названием уже существует",
    }
    if state == "23505":
        code, message = 409, "Запись уже существует"
    elif state in ("40001", "55P03", "40P01"):
        code, message = 409, "Конфликт транзакций. Повторите запрос"
    elif state == "23503":
        code, message = 400, "Связанная запись не найдена"
    elif state[:2] in ("22", "23"):
        code, message = 400, "Некорректные данные"
    elif (
        state.startswith("08")
        or state in ("57P01", "57P02", "57P03", "53300")
        or (not state and isinstance(exc, psycopg.OperationalError))
    ):
        code, message = 503, "База данных недоступна"
    else:
        code, message = 500, "Внутренняя ошибка базы данных"
    return JSONResponse({"error": rules.get(exc.diag.constraint_name, message)}, code)


def db():
    return psycopg.connect(row_factory=dict_row, connect_timeout=5)


def execute_all(sql, args=()):
    with db() as conn:
        return conn.execute(sql, args).fetchall()


def execute_one(sql, args):
    with db() as conn:
        row = conn.execute(sql, args).fetchone()
        if not row:
            raise HTTPException(404, "Запись не найдена")
        return row


def selected_user(user_id: ID = 1):
    return execute_one("SELECT id FROM users WHERE id=%s", (user_id,))


@app.get("/health")
def health():
    execute_all("SELECT 1")
    return {"status": "ok"}


@app.get("/users")
def users(limit: int = Query(30, ge=1, le=100), offset: int = Query(0, ge=0)):
    return execute_all(
        "SELECT id,email FROM users ORDER BY id LIMIT %s OFFSET %s", (limit, offset)
    )


@app.get("/", include_in_schema=False)
@app.get("/recommendations")
def recommendations(user=Depends(selected_user), limit: int = Query(10, ge=1, le=100)):
    return execute_all("SELECT * FROM recommendations(%s,%s)", (user["id"], limit))


@app.get("/reports/{report}")
def report(report: Literal["genre_performance", "user_segments", "top_titles"]):
    return execute_all(
        (File(__file__).parent / "database" / "reports" / (report + ".sql")).read_text(
            "utf8"
        )
    )


@app.get("/genres")
def genres():
    return execute_all("SELECT id,name FROM genres ORDER BY id")


TITLE_FIELDS = """t.id,t.name,t.kind,t.release_year,t.description,s.rating_count,s.average_score,
 ARRAY(SELECT g.id FROM title_genres tg JOIN genres g ON g.id=tg.genre_id WHERE tg.title_id=t.id ORDER BY g.id) AS genre_ids"""
SORTS = {
    "id": "t.id ASC",
    "name": "t.name ASC,t.id ASC",
    "year_desc": "t.release_year DESC,t.id ASC",
    "rating_desc": "s.average_score DESC NULLS LAST,t.id ASC",
    "popular": "s.rating_count DESC,t.id ASC",
}


@app.get("/titles")
def catalog(
    q: str = "",
    kind: str = "",
    genre_id: int = 0,
    year_from: int = 1888,
    year_to: int = 2100,
    sort: str = "id",
    limit: int = Query(30, ge=1, le=100),
    offset: int = Query(0, ge=0, le=1000000),
):
    if (
        len(q) > 200
        or kind not in ("", "movie", "series")
        or sort not in SORTS
        or not 0 <= genre_id < 2**63
        or year_from < 1888
        or year_to < year_from
        or year_to > 2100
    ):
        raise HTTPException(400, "invalid search or filter")
    sql = f"""SELECT {TITLE_FIELDS} FROM titles t JOIN title_statistics s ON s.title_id=t.id
    WHERE t.source_key IS NULL AND (%s='' OR strpos(lower(t.name),lower(%s))>0) AND (%s='' OR t.kind=%s)
    AND (%s=0 OR EXISTS(SELECT 1 FROM title_genres tg WHERE tg.title_id=t.id AND tg.genre_id=%s))
    AND t.release_year BETWEEN %s AND %s ORDER BY {SORTS[sort]} LIMIT %s OFFSET %s"""
    return execute_all(
        sql, (q, q, kind, kind, genre_id, genre_id, year_from, year_to, limit, offset)
    )


@app.get("/titles/{title_id}")
def get_title(title_id: int = Path(ge=1, le=2**63 - 1)):
    row = execute_one(
        f"SELECT {TITLE_FIELDS} FROM titles t JOIN title_statistics s ON s.title_id=t.id WHERE t.id=%s",
        (title_id,),
    )
    return row


@app.post("/titles", status_code=201)
def create_title(body: TitleBody):
    with db() as conn:
        row = conn.execute(
            "INSERT INTO titles(name,kind,release_year,description) VALUES (%s,%s,%s,%s) RETURNING id",
            (body.name, body.kind, body.release_year, body.description),
        ).fetchone()
        tid = row["id"]
        conn.cursor().executemany(
            "INSERT INTO title_genres(title_id,genre_id) VALUES (%s,%s)",
            ((tid, g) for g in set(body.genre_ids)),
        )
    return {"id": tid}


@app.put("/titles/{title_id}", status_code=204)
def update_title(body: TitleBody, title_id: int = Path(ge=1, le=2**63 - 1)):
    with db() as conn:
        cur = conn.execute(
            "UPDATE titles SET name=%s,kind=%s,release_year=%s,description=%s WHERE id=%s",
            (body.name, body.kind, body.release_year, body.description, title_id),
        )
        if not cur.rowcount:
            raise HTTPException(404, "resource not found")
        conn.execute("DELETE FROM title_genres WHERE title_id=%s", (title_id,))
        conn.cursor().executemany(
            "INSERT INTO title_genres(title_id,genre_id) VALUES (%s,%s)",
            ((title_id, g) for g in set(body.genre_ids)),
        )


@app.delete("/titles/{title_id}", status_code=204)
def delete_title(title_id: int = Path(ge=1, le=2**63 - 1)):
    with db() as conn:
        cur = conn.execute("DELETE FROM titles WHERE id=%s", (title_id,))
        if not cur.rowcount:
            raise HTTPException(404, "resource not found")


@app.put("/titles/{title_id}/rating", status_code=204)
def set_rating(
    body: RatingBody,
    title_id: int = Path(ge=1, le=2**63 - 1),
    user=Depends(selected_user),
):
    with db() as conn:
        conn.execute("SET LOCAL lock_timeout='2s'")
        if not conn.execute(
            "SELECT id FROM titles WHERE id=%s FOR KEY SHARE", (title_id,)
        ).fetchone():
            raise HTTPException(404, "resource not found")
        conn.execute(
            "INSERT INTO ratings(user_id,title_id,score) VALUES (%s,%s,%s) ON CONFLICT(user_id,title_id) DO UPDATE SET score=excluded.score",
            (user["id"], title_id, body.score),
        )
        conn.execute(
            "INSERT INTO history(user_id,title_id) VALUES (%s,%s) ON CONFLICT DO NOTHING",
            (user["id"], title_id),
        )


@app.put("/titles/{title_id}/favorite", status_code=204)
def set_favorite(title_id: int = Path(ge=1, le=2**63 - 1), user=Depends(selected_user)):
    with db() as conn:
        if not conn.execute(
            "SELECT id FROM titles WHERE id=%s FOR KEY SHARE", (title_id,)
        ).fetchone():
            raise HTTPException(404, "resource not found")
        conn.execute(
            "INSERT INTO favorites(user_id,title_id) VALUES (%s,%s) ON CONFLICT DO NOTHING",
            (user["id"], title_id),
        )


@app.put("/titles/{title_id}/history", status_code=204)
def set_history(title_id: int = Path(ge=1, le=2**63 - 1), user=Depends(selected_user)):
    with db() as conn:
        if not conn.execute(
            "SELECT id FROM titles WHERE id=%s FOR KEY SHARE", (title_id,)
        ).fetchone():
            raise HTTPException(404, "resource not found")
        conn.execute(
            "INSERT INTO history(user_id,title_id) VALUES (%s,%s) ON CONFLICT(user_id,title_id) DO UPDATE SET watched_at=now()",
            (user["id"], title_id),
        )


@app.delete("/titles/{title_id}/{kind}", status_code=204)
def delete_activity(
    title_id: int = Path(ge=1, le=2**63 - 1),
    kind: str = Path(),
    user=Depends(selected_user),
):
    tables = {"rating": "ratings", "favorite": "favorites", "history": "history"}
    if kind not in tables:
        raise HTTPException(404, "unknown activity")
    with db() as conn:
        conn.execute(
            f"DELETE FROM {tables[kind]} WHERE user_id=%s AND title_id=%s",
            (user["id"], title_id),
        )


@app.get("/ratings")
def ratings(
    limit: int = Query(30, ge=1, le=100),
    offset: int = Query(0, ge=0, le=1000000),
    user=Depends(selected_user),
):
    return execute_all(
        "SELECT r.title_id,t.name,r.score,r.updated_at FROM ratings r JOIN titles t ON t.id=r.title_id WHERE r.user_id=%s ORDER BY r.title_id LIMIT %s OFFSET %s",
        (user["id"], limit, offset),
    )


@app.get("/favorites")
def favorites(
    limit: int = Query(30, ge=1, le=100),
    offset: int = Query(0, ge=0, le=1000000),
    user=Depends(selected_user),
):
    return execute_all(
        "SELECT f.title_id,t.name FROM favorites f JOIN titles t ON t.id=f.title_id WHERE f.user_id=%s ORDER BY f.title_id LIMIT %s OFFSET %s",
        (user["id"], limit, offset),
    )


@app.get("/history")
def history(
    limit: int = Query(30, ge=1, le=100),
    offset: int = Query(0, ge=0, le=1000000),
    user=Depends(selected_user),
):
    return execute_all(
        "SELECT h.title_id,t.name,h.watched_at FROM history h JOIN titles t ON t.id=h.title_id WHERE h.user_id=%s ORDER BY h.title_id LIMIT %s OFFSET %s",
        (user["id"], limit, offset),
    )


COLLECTION_SQL = "c.id,c.name,ARRAY(SELECT title_id FROM collection_items WHERE collection_id=c.id ORDER BY title_id) AS titles"


@app.get("/collections")
def collections(
    limit: int = Query(30, ge=1, le=100),
    offset: int = Query(0, ge=0, le=1000000),
    user=Depends(selected_user),
):
    return execute_all(
        f"SELECT {COLLECTION_SQL} FROM collections c WHERE c.user_id=%s ORDER BY c.id LIMIT %s OFFSET %s",
        (user["id"], limit, offset),
    )


@app.get("/collections/{collection_id}")
def get_collection(
    collection_id: int = Path(ge=1, le=2**63 - 1), user=Depends(selected_user)
):
    return execute_one(
        f"SELECT {COLLECTION_SQL} FROM collections c WHERE c.user_id=%s AND c.id=%s",
        (user["id"], collection_id),
    )


@app.post("/collections", status_code=201)
def create_collection(body: CollectionBody, user=Depends(selected_user)):
    with db() as conn:
        row = conn.execute(
            "INSERT INTO collections(user_id,name) VALUES (%s,%s) RETURNING id",
            (user["id"], body.name.strip()),
        ).fetchone()
        cid = row["id"]
        conn.cursor().executemany(
            "INSERT INTO collection_items(collection_id,title_id) VALUES (%s,%s)",
            ((cid, t) for t in set(body.titles)),
        )
    return {"id": cid}


@app.put("/collections/{collection_id}", status_code=204)
def update_collection(
    body: CollectionBody,
    collection_id: int = Path(ge=1, le=2**63 - 1),
    user=Depends(selected_user),
):
    with db() as conn:
        cur = conn.execute(
            "UPDATE collections SET name=%s WHERE user_id=%s AND id=%s",
            (body.name.strip(), user["id"], collection_id),
        )
        if not cur.rowcount:
            raise HTTPException(404, "resource not found")
        conn.execute(
            "DELETE FROM collection_items WHERE collection_id=%s", (collection_id,)
        )
        conn.cursor().executemany(
            "INSERT INTO collection_items(collection_id,title_id) VALUES (%s,%s)",
            ((collection_id, t) for t in set(body.titles)),
        )


@app.delete("/collections/{collection_id}", status_code=204)
def delete_collection(
    collection_id: int = Path(ge=1, le=2**63 - 1), user=Depends(selected_user)
):
    with db() as conn:
        cur = conn.execute(
            "DELETE FROM collections WHERE user_id=%s AND id=%s",
            (user["id"], collection_id),
        )
        if not cur.rowcount:
            raise HTTPException(404, "resource not found")
