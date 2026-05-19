# StoreSystem

Локальная учебная песочница для практики QA-автоматизации: микросервисное приложение управления складом на FastAPI с Postgres, Kafka, Redis и ELK-стеком.

Этот репозиторий — независимая локальная копия, форкнутая от ветки `feature4_fixed` исходного проекта Александра Мешкова (см. раздел *Происхождение*). Используется автономно, без связи с исходным remote.

## Что внутри

| Сервис | Стек | Порт | Назначение |
|---|---|---|---|
| `auth_service` | FastAPI + Jinja2 + JWT | 8001 | Регистрация, логин, UI, проверка токенов |
| `products_service` | FastAPI + SQLAlchemy | 8002 | Каталог товаров, склады, поставщики |
| `orders_service` | FastAPI + Strawberry GraphQL | 8003 | Заказы (только GraphQL) |
| `chat_service` | FastAPI + WebSocket | 8004 | Чат поддержки с историей |
| Postgres × 4 | postgres:12 | 5435–5440 | Отдельная БД на каждый сервис |
| Kafka | apache/kafka:3.8 (KRaft) | 9092 | Брокер для интеграции сервисов |
| Redis | redis:6.2 | 6379 | Очередь approval-товаров + кеш чата |
| ELK | elasticsearch/logstash/kibana 7.17 | 9200/5044/5601 | Сбор и просмотр логов |
| Kafka UI | provectuslabs/kafka-ui | 9095 | Web-UI для топиков |

## Технологический стек

- **Python 3.10**, FastAPI, Pydantic (V2 с остатками V1-стиля)
- **PostgreSQL 12**, SQLAlchemy
- **Apache Kafka 3.8** в KRaft-режиме (без Zookeeper)
- **Redis 6.2**
- **Elasticsearch / Logstash / Kibana / Filebeat 7.17**
- **Strawberry GraphQL** в `orders_service`
- **WebSocket** в `chat_service`
- **Docker Compose** для оркестрации

## Быстрый старт

### Требования
- Docker Engine 24+ и Docker Compose plugin
- ~4 ГБ свободной RAM (полный стек с ELK)
- Свободные порты: 5435–5440, 5601, 6379, 8001–8004, 9092, 9095, 9200, 5044

### Запуск

```bash
# Полный стек с ELK
docker compose up -d

# Облегчённый вариант без ELK (~2 ГБ RAM)
docker compose -f docker-compose-without-elk.yml up -d

# Проверка статуса
docker compose ps
```

Полный старт занимает 45–60 секунд. Готовность: все 4 БД и Kafka должны быть в статусе `healthy`. Бизнес-сервисы стартуют **с первого раза** без рестартов (благодаря `depends_on: service_healthy`).

### Проверка работоспособности

```bash
curl http://localhost:8001/login/        # 200, HTML формы логина
curl http://localhost:8001/docs          # Swagger auth_service
curl http://localhost:8002/docs          # Swagger products_service
curl http://localhost:8003/docs          # Swagger orders_service
curl http://localhost:8003/graphql       # GraphiQL playground
curl http://localhost:8004/docs          # Swagger chat_service
```

### Остановка

```bash
# Остановить сервисы, сохранив данные БД
docker compose down

# Полный сброс (УНИЧТОЖАЕТ данные!)
docker compose down -v
rm -rf ./docker-data
```

## Ключевые URL после запуска

| Что | URL |
|---|---|
| Главная (UI логина) | http://localhost:8001/login/ |
| Регистрация | http://localhost:8001/register/ |
| Swagger auth | http://localhost:8001/docs |
| Swagger products | http://localhost:8002/docs |
| Swagger orders | http://localhost:8003/docs |
| GraphQL Playground | http://localhost:8003/graphql |
| Swagger chat | http://localhost:8004/docs |
| Kafka UI | http://localhost:9095 |
| Kibana | http://localhost:5601 |
| Elasticsearch | http://localhost:9200 |

## Учётные данные БД (для отладки)

| БД | Хост | Порт | Пользователь | Пароль | База |
|---|---|---|---|---|---|
| auth | localhost | 5435 | `storage_admin` | `THw7l0bxvPPkWUhP` | `strg_users_db` |
| products | localhost | 5436 | `storage_admin` | `THw7l0bxvPPkWUhP` | `strg_products_db` |
| orders | localhost | 5437 | `storage_admin` | `THw7l0bxvPPkWUhP` | `strg_orders_db` |
| chat | localhost | 5440 | `chat_user` | `THw7l0bxvPPkWUhP` | `chat_db` |

Подключение из контейнера:
```bash
docker compose exec db_auth psql -U storage_admin -d strg_users_db
```

## Создание суперадмина

Публичного эндпоинта для регистрации суперадмина нет. После обычной регистрации поднять права через прямой UPDATE:

```bash
docker compose exec db_auth psql -U storage_admin -d strg_users_db \
  -c "UPDATE users SET is_superadmin = true WHERE email = '<your_email>';"
```

## Тестирование

В каталоге `./sandbox_tests/` лежат bash-скрипты для смоук-тестирования и позитивных флоу:

```bash
cd sandbox_tests/scripts
bash 02_smoke.sh                 # массовый смоук всех эндпоинтов
bash 03_positive_flows.sh        # позитивные флоу обычного юзера
bash 04_superadmin_flow.sh       # флоу суперадмина (через psql promote)
bash 05_validation_negative.sh   # негативные кейсы валидации регистрации
```

Каждый скрипт принимает суффикс-метку и сохраняет результаты в `sandbox_tests/runs/<smoke|flows|...>_<label>/`. Каталог `runs/` игнорируется в git (одноразовые артефакты).

Инвентарь API — в `./sandbox_tests/inventory/endpoints.md` (53+ эндпоинтов с auth-требованиями).

## История исследования и фиксов

Подробная история — в [`INVESTIGATION.md`](./INVESTIGATION.md). Кратко: репозиторий прошёл четыре сессии работы (онбординг, фиксы compose, проверка API, точечные правки кода). Из 9 первоначально найденных дефектов 6 исправлены как блокирующие; 3 (+ 5 SUSP-находок) оставлены как учебный материал для упражнений в распознавании багов.

## Решение проблем

См. [`TROUBLESHOOTING.md`](./TROUBLESHOOTING.md) — типовые проблемы запуска и работы со стендом.

## Происхождение

Проект — независимая локальная адаптация ветки `feature4_fixed` учебной песочницы **Store Manager**, созданной **Александром Мешковым**:

- Telegram-канал автора: [@QAtestgrow](https://t.me/QAtestgrow)
- Boosty с курсом ручного тестирования и QA-практики: https://boosty.to/ameshkov

Оригинальный код, архитектура микросервисов и доменная модель — авторства Александра Мешкова. В текущем репозитории внесены минимальные правки для устранения блокирующих дефектов и приведены в порядок compose-файлы (детали — в `INVESTIGATION.md`).

Этот форк используется для практики автоматизации тестирования в рамках курса автора репозитория и не предназначен для коммерческого использования.

## Лицензия

См. условия использования у автора оригинального проекта.
