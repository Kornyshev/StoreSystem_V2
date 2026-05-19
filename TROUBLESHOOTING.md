# Troubleshooting

Типовые проблемы запуска и работы со стендом StoreSystem и их решения.

---

## Стенд не поднимается

### Симптом: `docker compose up -d` падает с ошибкой про занятый порт

```
Error: port is already allocated
```

**Диагностика**:
```bash
# Найти, что занимает порт (macOS / Linux)
lsof -i :8001
lsof -i :5435
# или
ss -tlnp | grep <port>
```

**Решение**: остановить конфликтующий процесс или изменить проброс порта в нужном compose-файле (`docker-compose.yml` / `docker-compose-without-elk.yml`).

### Симптом: контейнер `kafka` не становится healthy за 2+ минуты

**Диагностика**:
```bash
docker compose logs kafka --tail=100
```

**Частые причины**:
- Недостаточно RAM (Kafka требует ~1 ГБ свободной памяти)
- Старые данные в volume несовместимы с новой версией. Решение:
  ```bash
  docker compose down
  docker volume rm storesystem_kafka_data 2>/dev/null
  docker compose up -d
  ```

### Симптом: один из сервисов вечно в статусе `restarting`

**Диагностика**:
```bash
docker compose ps
docker compose logs <service> --tail=200
```

**Частые причины**:
- БД ещё не готова — подождать 30 секунд, проверить ещё раз
- Изменения в коде, контейнер собран на старой версии:
  ```bash
  docker compose up -d --build <service>
  ```
- Бизнес-сервис не дождался healthcheck БД — проверить, что в `depends_on` указан `condition: service_healthy` для соответствующей БД

---

## Проблемы со сборкой образов

### Симптом: `pip install` падает на отсутствии пакета

**Решение**:
```bash
docker compose build --no-cache <service>
docker compose up -d <service>
```

### Симптом: ошибка `failed to fetch` от Docker Hub

**Решение**:
- Проверить интернет-соединение
- Попробовать `docker pull <image>` напрямую — увидеть точную ошибку
- На macOS — перезапустить Docker Desktop
- При нестабильной сети тянуть образы по очереди:
  ```bash
  docker pull postgres:12-bullseye
  docker pull apache/kafka:3.8.0
  docker pull redis:6.2
  docker pull elasticsearch:7.17.18
  docker pull python:3.10-bullseye
  ```

---

## Проблемы с данными БД

### Симптом: после перезапуска данные пропали

Проверить, не использовался ли `down -v`:
```bash
ls -la ./docker-data/
```

Если каталог пуст или удалён — данные действительно потеряны. Bind-mounts смонтированы в `./docker-data/{auth_db,products_db,orders_db,chat_db}` и сохраняются между обычными `docker compose down` / `up`.

### Симптом: «relation does not exist» или «таблица не существует» при первом запросе

При первом старте каждого сервиса SQLAlchemy создаёт таблицы через `init_db()`. Если это не произошло (например, сервис упал до этого момента):

```bash
docker compose logs <service> --tail=100 | grep -i "create table\|init"
docker compose restart <service>
```

После рестарта init_db выполнится повторно (идемпотентен).

### Симптом: коннект к БД с хоста (localhost:5435) висит

Проверить, что Postgres healthy и порт проброшен:
```bash
docker compose ps db_auth
docker compose port db_auth 5432
nc -zv localhost 5435
```

---

## Проблемы с тестами

### Симптом: `04_superadmin_flow.sh` не может создать суперадмина

Создание суперадмина — через прямой UPDATE в БД (нет публичного эндпоинта):
```bash
docker compose exec db_auth psql -U storage_admin -d strg_users_db \
  -c "UPDATE users SET is_superadmin = true WHERE email = '<email>';"
```

### Симптом: смоук возвращает 500 на UI-роутах

Если воспроизводится `TypeError: unhashable type: 'dict'` — значит, фикс БАГ-01 откатился. Проверить `auth_service/main.py` и `auth_service/app/routes.py` на наличие старого паттерна:

```python
# ПЛОХО (старый Starlette API)
templates.TemplateResponse("name.html", {"request": request})

# ХОРОШО (Starlette 1.0+)
templates.TemplateResponse(request, "name.html")
```

Проверить через grep:
```bash
grep -nE 'TemplateResponse\("' auth_service/
```
Если что-то найдено — это новый клон бага.

### Симптом: позитивный флоу падает на регистрации с 422

Проверить, что значения соответствуют валидации:
- `name`: только буквы (латиница/кириллица), цифры, пробелы; 3–50 символов; без ведущих/трейлинг пробелов
- `email`: валидный формат
- `password`: 8+ символов

Эти правила восстановлены после FIX-1 (детали в `INVESTIGATION.md`).

---

## Полный сброс среды

Если стенд в неопределённом состоянии и нужна полная очистка:

```bash
docker compose down -v
rm -rf ./docker-data
docker compose up -d --build
```

⚠️ Это уничтожит все данные БД, придётся регистрироваться заново.

---

## Чек-лист «всё совсем плохо»

1. `docker info` — Docker запущен и здоров?
2. `df -h` — есть место на диске? (Docker любит занимать гигабайты)
3. `docker system df` — сколько съели образы и volumes?
4. `docker system prune -a --volumes` — большая чистка (⚠️ УНИЧТОЖИТ всё неиспользуемое: и наши volumes тоже)
5. После prune — `docker compose up -d --build`
