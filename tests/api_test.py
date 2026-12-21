"""Run against the local teaching database only."""

import json, uuid, os
from urllib.request import Request, urlopen
from urllib.error import HTTPError

BASE = os.getenv("API_URL", "http://127.0.0.1:8080")


def api(method, path, body=None, status=200):
    req = Request(
        BASE + path,
        None if body is None else json.dumps(body).encode(),
        {"Content-Type": "application/json"},
        method=method,
    )
    try:
        response = urlopen(req, timeout=15)
    except HTTPError as e:
        response = e
    with response:
        data = response.read()
        assert response.status == status, (method, path, response.status, data)
        return json.loads(data) if data else None


def get(path):
    return api("GET", path)


def check():
    assert get("/health") == {"status": "ok"}
    assert get("/") == get("/recommendations?user_id=1")
    assert "/recommendations" in get("/openapi.json")["paths"]
    api("GET", "/titles?limit=101", status=400)
    api("GET", "/recommendations?user_id=9223372036854775807", status=404)
    for report in ("genre_performance", "user_segments", "top_titles"):
        assert isinstance(get("/reports/" + report), list)
    print("Health, reports and validation OK")
    prefix = uuid.uuid4().hex
    ids = []
    collection = None

    def film(label, genres, year=2000):
        obj = dict(
            name=prefix + label, kind="movie", release_year=year, genre_ids=genres
        )
        tid = api("POST", "/titles", obj, 201)["id"]
        ids.append(tid)
        return "/titles/" + str(tid)

    try:
        a = film("control", [3])
        b = film("candidate", [2])
        c = film("signal", [2])
        d = film("future", [2], 2100)
        assert len(get("/titles?q=" + prefix + "&sort=name&limit=2")) == 2
        obj = dict(name=prefix + "new", kind="movie", release_year=2021, genre_ids=[3])
        api("PUT", a, obj, 204)
        assert get(a)["name"] == obj["name"]
        api("PUT", a, dict(obj, genre_ids=[999999999]), 400)
        assert get(a)["genre_ids"] == [3]
        print("Catalog CRUD and rollback OK")
        api("PUT", d + "/rating", {"score": 4}, 400)
        api("PUT", c + "/rating", {"score": 6}, 400)

        def rec():
            return get("/recommendations?user_id=3&limit=100")

        before = rec()

        def score(items):
            return next(x["matches"] for x in items if x["id"] == ids[1])

        api("PUT", c + "/rating?user_id=3", {"score": 5}, 204)
        after = rec()
        assert score(after) == score(before) + 1
        assert ids[2] not in [x["id"] for x in after]
        assert ids[2] in [x["title_id"] for x in get("/history?user_id=3&limit=100")]
        api("PUT", c, dict(obj, release_year=2100), 400)
        api("PUT", c + "/rating?user_id=3", {"score": 2}, 204)
        assert score(rec()) == score(before)
        api("DELETE", c + "/rating?user_id=3", status=204)
        api("DELETE", c + "/history?user_id=3", status=204)
        assert ids[2] in [x["id"] for x in rec()]
        print("Ratings, history and recommendations OK")
        api("PUT", a + "/favorite", status=204)
        assert ids[0] in [r["title_id"] for r in get("/favorites?limit=100")]
        api("DELETE", a + "/favorite", status=204)
        assert ids[0] not in [r["title_id"] for r in get("/favorites?limit=100")]
        print("Favorites OK")
        data = {"name": prefix, "titles": ids[:2]}
        bad = {"name": prefix + "bad", "titles": [ids[0], 9223372036854775807]}
        api("POST", "/collections", bad, 400)
        assert not any(x["name"] == bad["name"] for x in get("/collections?limit=100"))
        cid = api("POST", "/collections", data, 201)["id"]
        collection = "/collections/" + str(cid)
        assert "существует" in api("POST", "/collections", data, 409)["error"]
        api("GET", collection + "?user_id=2", status=404)
        api("PUT", collection, bad, 400)
        assert get(collection) == dict(data, id=cid)
        api("PUT", collection, dict(data, titles=[]), 204)
        assert not get(collection)["titles"]
        print("Collections, duplicate and atomic rollback OK")
    finally:
        if collection:
            api("DELETE", collection, status=204)
        for tid in ids:
            api("DELETE", "/titles/" + str(tid), status=204)
    api("GET", collection, status=404)
    api("GET", a, status=404)
    print("API OK")


if __name__ == "__main__":
    check()
