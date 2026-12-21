# Cinema · рекомендации фильмов

Локальный учебный проект. В каталоге 14 фильмов и сериалов, пять демонстрационных зрителей. Дополнительные данные для экспериментов учитываются в отчётах, но скрыты из рекомендаций и каталога. Параметр user_id выбирает зрителя без проверки личности. Не публикуйте приложение в интернете.

## Запуск

Распакуйте папку Cinema отдельно от предыдущей версии. Откройте в VS Code папку с compose.yaml. Нужны запущенный Docker с Compose v2, Python 3 и свободный порт 8080. Первая сборка скачивает образы и зависимости. Старую версию остановите в её каталоге через docker compose down. У этой сборки отдельный том проекта cinema-course. Данные из старой версии не переносятся.

В PowerShell выполните

~~~powershell
if (!(Test-Path .env)) {
    python -c "import secrets; print('POSTGRES_PASSWORD='+secrets.token_hex(24)); print('APP_PASSWORD='+secrets.token_hex(24))" | Set-Content -Encoding ascii .env
}
docker compose up -d --build
docker compose ps -a
~~~

В WSL вместо блока выше можно выполнить sh scripts/start.sh и docker compose ps -a. Оставьте .env на месте и не публикуйте его. Для db и api дождитесь healthy, для migrate нормален выход с кодом 0. При ошибке проверьте docker compose logs migrate api. Остановка — docker compose down. Повторный запуск — docker compose up -d.

## Демонстрация

1. Откройте http://localhost:8080/ и http://localhost:8080/?user_id=2. В исходном наборе у Анны первой идёт Dune, у Ивана — The Grand Budapest Hotel. Для Ольги без оценок используйте user_id=3.
2. В http://localhost:8080/docs выберите PUT /titles/{title_id}/rating, Try it out, title_id 12, user_id 1 и тело {"score":5}. Нажмите Execute. После ответа 204 фильм исчезнет из выдачи и появится в /history?user_id=1. Для возврата удалите оценку и просмотр двумя DELETE. Для загрузки Swagger нужен интернет.
3. Через POST /collections создайте {"name":"Космос","titles":[1,6]}. Измените подборку через PUT. Попробуйте повторно создать подборку с тем же именем — ответ 409. Через GET /reports/{report} откройте три отчёта.
4. В терминале выполните docker compose exec db psql -U recommender -d recommender. В psql доступны команды

~~~sql
\dt
SELECT * FROM recommendations(1,10);
SELECT * FROM rating_audit ORDER BY id DESC LIMIT 5;
SELECT * FROM collection_audit ORDER BY id DESC LIMIT 5;
\q
~~~

## Как устроен проект

FastAPI проверяет формат входных данных и управляет транзакциями. При успешном выходе из блока подключения psycopg фиксирует изменения, при исключении откатывает их. Так оценка сохраняется вместе с просмотром, а подборка — вместе с составом. Ошибки ввода и отсутствующих ссылок дают 400, отсутствие объекта — 404, дубликаты и конфликты — 409, недоступность БД — 503, прочие ошибки SQL — 500.

PostgreSQL хранит связи, ведёт аудит оценок и строк подборок, проверяет правила при записи из любого клиента. Состав подборки отдельно не журналируется. Миграция 006 запрещает оценки до года выпуска, перенос оценённого фильма на будущий год, просмотры из будущего и более 100 разных фильмов в подборке. При добавлении блокируется строка подборки, чтобы два клиента при READ COMMITTED не заняли последнее место одновременно.

Функция user_genre_profile считает по жанрам фильмы с оценкой 4 или 5. Функция recommendations суммирует эти количества по жанрам кандидата (matches), исключает просмотренные и оценённые фильмы. При равенстве учитываются средний балл и ID. Расчёт выполняется рядом с данными без выгрузки всего каталога в Python. При отсутствии предпочтений решает средний балл. Материализованный снимок популярности обновляет database/experiments/refresh.sql.

## Проверки после запуска

В PowerShell в одном терминале

~~~powershell
python tests/api_test.py
python tests/concurrency_test.py
foreach ($t in 'verify','rules','collection_check','analytics') {
    docker compose exec -T db psql -X -U recommender -d recommender -v ON_ERROR_STOP=1 -f "/database/experiments/$t.sql"
    if ($LASTEXITCODE -ne 0) { throw $t }
}
~~~

В WSL можно выполнить sh scripts/check.sh. Используйте учебную базу со стандартным наполнением и без параллельного редактирования. Тесты создают и удаляют временные фильмы. Записи аудита сохраняются. Для теста рекомендаций нужен исходный профиль 3 с короткой историей и каталог до 100 доступных фильмов.

В тесте конкурентности два независимых подключения работают с одной оценкой. Пока A держит изменение, сервер возвращает 409 после 2 секунд ожидания, а B видит старое значение и получает SQLSTATE 55P03 при попытке записи с тайм-аутом 750 мс. После отката B и фиксации A остаётся оценка 5 и одна запись истории. При READ COMMITTED повторное чтение видит изменение 5 → 4. REPEATABLE READ удерживает снимок 4 → 4, после завершения видна новая оценка 2.

В tests/results.txt приведён вывод локального запуска PostgreSQL 16.2 и Uvicorn без Docker. В этом режиме второй тест запускался с --local в окружении роли приложения. Запуск через Compose проверяется отдельно.

## Производительность

В PowerShell на отдельной учебной базе без одновременной работы API

~~~powershell
docker compose exec -T db psql -X -U recommender -d recommender -v ON_ERROR_STOP=1 -v user_count=1000 -v title_count=1000 -v ratings_per_user=100 -f /database/seed.sql
docker compose exec -T db psql -X -U recommender -d recommender -f /database/experiments/counts.sql
docker compose exec -T db psql -X -U recommender -d recommender -v ON_ERROR_STOP=1 -f /database/experiments/benchmarks.sql
~~~

В plans.txt четыре серии на PostgreSQL 16.2, Linux, 100 000 синтетических оценок плюс демонстрационные. Первая серия для прогрева. Медианы Execution Time трёх остальных серий в миллисекундах.

| Запрос | Без исследуемых индексов | мс | С индексами | мс |
|---|---|---:|---|---:|
| Последние просмотры | Bitmap Heap Scan и сортировка | 0,131 | Index Scan | 0,024 |
| Оценки фильма | Seq Scan | 4,545 | Bitmap Heap Scan | 0,094 |
| Сериалы по годам | Seq Scan | 0,099 | Index Only Scan | 0,026 |

Индекс истории отдаёт первые 10 строк в нужном порядке. Индекс оценок исключает просмотр всей таблицы. Индекс каталога покрывает поля выборки. Дополнительные индексы занимают место и увеличивают стоимость записи. В эксперименте DROP INDEX отменяется через ROLLBACK.
