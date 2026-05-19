# Investigation History — StoreSystem

История исследования и фиксов учебной песочницы StoreSystem (форк ветки `feature4_fixed`).
Работа проводилась в **четыре сессии** на локальной копии без push в исходный репозиторий автора.

База ветки: коммит `cb2708b` *fixed uuid on chat_id* (последний коммит `feature4_fixed`). Накопительный diff финальной волны фиксов:

```
auth_service/app/routes.py     |  4 ++--
auth_service/app/schemas.py    |  8 +-------
auth_service/main.py           | 25 +++++++++++------------
docker-compose-without-elk.yml | 46 +++++++++++++++++++++++++++++++++++++-----
docker-compose.yml             | 46 +++++++++++++++++++++++++++++++++++++-----
.gitignore                     | заменён (учебные merge-маркеры)
5 files changed, ~97 insertions(+), ~32 deletions(-)
```

---

## Сессия 1 — онбординг и карта стенда

**Что сделали**: подняли стенд на `feature4_fixed`, разобрали архитектуру, составили карту 16 сервисов.

### Архитектура

- **4 бизнес-микросервиса FastAPI** на Python 3.10: `auth_service`, `products_service`, `orders_service`, `chat_service`
- **4 Postgres 12** (по одной БД на сервис): `db_auth` (5435), `db_products` (5436), `db_orders` (5437), `db_chats` (5440)
- **Kafka 3.8** в режиме KRaft (без Zookeeper)
- **Redis 6.2** — очередь товаров на approval + кеш чата
- **ELK 7.17** — `elasticsearch` (9200), `logstash` (5044), `kibana` (5601), `filebeat` (сбор с auth+products)
- **Kafka UI** (9095) для просмотра топиков

### Ключевые URL

| Что | URL |
|---|---|
| Auth UI / REST | http://localhost:8001 |
| Products REST | http://localhost:8002/docs |
| Orders REST + GraphQL | http://localhost:8003/docs , http://localhost:8003/graphql |
| Chat REST + WebSocket | http://localhost:8004/docs |
| Kafka UI | http://localhost:9095 |
| Kibana | http://localhost:5601 |

### Найденные дефекты при первом запуске

9 дефектов разной тяжести: от блокирующих UI 500-ок до косметических warning'ов. См. детали ниже.

---

## Сессия 2 — первая волна фиксов

**Скоуп**: 5 блокирующих/инфраструктурных дефектов (БАГ-01, 03, 04, 05, 07, 08). Оставлены как учебный материал: БАГ-02 (merge-маркеры в `.gitignore`), БАГ-06 (пустые `init.sql`), БАГ-09 (warnings и дубль `kafka-python` в requirements).

| ID | Симптом | Файл | Суть фикса |
|---|---|---|---|
| **БАГ-01** | `GET /login/` → HTTP 500, `TypeError: unhashable type: 'dict'` | `auth_service/app/routes.py:136` | Starlette 1.0 изменил сигнатуру `TemplateResponse`: теперь `(request, name, context)`. Старый вызов `("login.html", {"request": request})` ломался на Jinja `cache.get(dict)`. Переписано на новый порядок аргументов |
| **БАГ-03** | `DATABASE_URL=...@db:5432` для auth_service, но контейнер БД называется `db_auth` | `docker-compose*.yml` | Расследование: DSN жёстко зашит в `auth_service/app/config.py:2` как `postgresql://...@db_auth:5432/...`. Переменная `DATABASE_URL` из compose **не используется**. Compose-значение приведено в соответствие с кодом для консистентности |
| **БАГ-04 / 05** | Bind-mount к несуществующим `init_products.sql` / `init_chat.sql` (Docker создавал пустые stub-каталоги) | `docker-compose*.yml` | Удалены сломанные bind-mounts из `db_products` и `db_chats`. Схемы БД и так создаются через SQLAlchemy `init_db()` |
| **БАГ-07** | Бизнес-сервисы падают на первом старте (`Application startup failed`), поднимаются только через `restart_policy: on-failure` | `docker-compose*.yml` | Добавлен `healthcheck: pg_isready -U <user> -d <db>` для всех 4 Postgres + переписаны `depends_on` бизнес-сервисов в длинную форму с `condition: service_healthy` |
| **БАГ-08** | Warning об устаревшем `version: "3.9"` | `docker-compose*.yml` | Поле удалено в обоих файлах |

### Результат сессии 2
- Compose стартует без warning об устаревшем `version`
- Все 4 БД и Kafka получают статус `(healthy)`
- Бизнес-сервисы стартуют **с первого раза**, без рестартов
- Время полного старта: ~45–60 секунд (было ~60–90 с с цепочкой рестартов)
- `GET /login/` → 200 (форма авторизации)

---

## Сессия 3 — проверка API

**Что сделали**: построили инвентарь 53+ эндпоинтов из исходников и OpenAPI, прогнали смоук + 6 позитивных флоу через curl. Сохранены в `sandbox_tests/`.

### Инвентарь API

| Сервис | REST | GraphQL | WebSocket | UI (Jinja) |
|---|---|---|---|---|
| auth_service (8001) | 11 + 3 internal | — | — | 13 страниц |
| products_service (8002) | ~28 | — | — | — |
| orders_service (8003) | — | 1 endpoint, Query `getOrder, listOrders, listAllOrders`, Mutation `createOrder, updateOrderStatus` | — | — |
| chat_service (8004) | 6 | — | да (не покрыт curl) | — |

### Главная находка: 12 клонов БАГ-01

Тот же дефект `TemplateResponse` встречался ещё в **12 UI-роутах**:

- `auth_service/app/routes.py`: `/register/`
- `auth_service/main.py`: `/products`, `/suppliers`, `/warehouses`, `/pending-approval`, `/user-list`, `/orders`, `/cart`, `/shipments`, `/warehouses_detail/{id}`, `/chat-ui`, `/admin_orders`

Все 12 точечно пофиксили по тому же паттерну: `TemplateResponse(name, context)` → `TemplateResponse(request, name, context)`. Особый случай — `/warehouses_detail/{warehouse_id}` (передаёт доп. контекст), отдельно учтён.

### Зафиксированы как учебный материал (НЕ исправлены)

| ID | Находка | Где в коде |
|---|---|---|
| **SUSP-1** | Создание чата требует superadmin (`require_admin=True`) | `chat_service/app/routes.py:20` |
| **SUSP-2** | PK поля называются `supplier_id`/`warehouse_id`, не общепринятый `id` | `products_service/app/schemas.py:430-431` и др. |
| **SUSP-3** | `WarehouseCreate` требует обязательные `current_stock` и `is_active` при создании пустого склада | `products_service/app/schemas.py:443+` |
| **SUSP-4** | GraphQL `OrderType` без полей `id`/`total` — только `orderId, userId, status, createdAt, updatedAt, orderItems` | `orders_service/app/graphql.py` |
| **SUSP-6** | DSN захардкожен в `auth_service/app/config.py:2`, переменная `DATABASE_URL` из compose не читается | `auth_service/app/config.py`, `database.py` |

### Результат сессии 3
- Смоук 53 эндпоинтов: было 12 × 500, стало **0 × 5xx**
- Позитивные флоу register → login → verify-token → list products/suppliers/warehouses → GraphQL introspection прошли полностью
- Создание supplier под superadmin (через прямой UPDATE в БД) прошло

---

## Сессия 4 — финальные точечные фиксы

**Скоуп**: 3 реальных дефекта в коде (не учебных решений):

| ID | Симптом | Файл | Суть фикса |
|---|---|---|---|
| **FIX-1 (SUSP-5)** | Два метода с именем `validate_name` (стр. 17 и 25). Pydantic выдавал warning `'validate_name' overrides`, второй метод перекрывал первый → **валидация имени пользователя в `UserCreate` через regex была мертва** | `auth_service/app/schemas.py:25` | Второй метод переименован в `validate_password` |
| **FIX-2** | Класс `LoginResponse` объявлен дважды (стр. 64 — 3 поля; стр. 70 — 5 полей, надмножество). Python оставлял второе, первое — мёртвый код | `auth_service/app/schemas.py:64-67` | Удалено первое определение |
| **FIX-3** | Функция `def get_user_list` объявлена дважды (стр. 91 и 96) с декораторами `/user-list` и `/orders`. FastAPI оба роута регистрировал корректно (декораторы), но имя в namespace модуля перезаписывалось | `auth_service/main.py:97` | Вторая функция переименована в `get_orders_page` |

### Проверка валидации (FIX-1)

После фикса прогнан `sandbox_tests/scripts/05_validation_negative.sh` с 9 кейсами регистрации:

| # | Кейс | Ответ |
|---|---|---|
| 01 | Валидное имя | 201 ✅ |
| 02 | Пустое имя | 422 ✅ |
| **03** | **Только пробелы** | **422 ✅ (regex активен)** |
| **04** | **Ведущий пробел** | **422 ✅ (regex активен)** |
| 05 | 2 символа | 422 ✅ |
| 06 | 51 символ | 422 ✅ |
| 07 | 3 символа (граница) | 201 ✅ |
| 08 | 50 символов (граница) | 201 ✅ |
| 09 | Невалидный email | 422 ✅ |

До FIX-1 кейсы 03/04 проходили бы — длина и тип удовлетворяли `constr`, регулярка не применялась. После — regex `(?!\s*$)(?!\s).{3,50}$` отбивает их с детальным сообщением.

Подтверждение в логах: `docker compose logs auth_service | grep -c "validate_name.*overrides"` → **0** (было ≥1).

### Дополнительно в сессии 4 (финализация репозитория)

- Учебные merge-маркеры в `.gitignore` (БАГ-02) — заменены на корректные правила
- Каталог `sandbox_tests/runs/` (~1.6 MB одноразовых логов) удалён
- Бэкап-файлы сессий `*.backup-pre-*` удалены
- 4 промежуточных отчёта переплавлены в этот документ + `README.md` + `TROUBLESHOOTING.md`

---

## Итоговое состояние

- **0 × HTTP 5xx** на смоук-проходе по 53 эндпоинтам
- Все 4 БД и Kafka — `healthy`, бизнес-сервисы стартуют **с первого раза** без рестартов
- Время полного старта стенда: **~45–60 секунд**
- Валидация имени пользователя при регистрации **восстановлена и работает**
- Артефакты тестирования (bash-скрипты, OpenAPI выгрузки, инвентарь эндпоинтов) сохранены в `./sandbox_tests/`
- Все правки локальные; репозиторий отвязан от исходного remote

## Что осталось как учебный материал

Если у студента есть желание попрактиковаться в распознавании багов / разработке тестов:

- **SUSP-1** — права на создание чата
- **SUSP-2** — несогласованное именование PK в API
- **SUSP-3** — обязательные поля у склада
- **SUSP-4** — отсутствующие поля в GraphQL OrderType
- **SUSP-6** — DSN хардкодится в коде
- **БАГ-06** — пустые init.sql в auth/chat
- **БАГ-09** — дубль `kafka-python` и Pydantic V1-стиль (`orm_mode`, `schema_extra`) на V2

## Происхождение

См. раздел *Происхождение* в [`README.md`](./README.md).
