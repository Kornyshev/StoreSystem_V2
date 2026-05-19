# Endpoint Inventory — feature4_fixed

## auth_service (http://localhost:8001)

### REST (`auth_service/app/routes.py`)
| Метод | Путь | Auth | Тело | Назначение | Файл:строка |
|---|---|---|---|---|---|
| GET | /register/ | нет | — | Jinja страница регистрации | routes.py:76 |
| POST | /register/ | нет | UserCreate{name,email,password} | Регистрация юзера | routes.py:81 |
| GET | /login/ | нет | — | Jinja страница логина (**фикс БАГ-01 применён**) | routes.py:134 |
| POST | /login/ | нет | Login{email,password} | Логин → JWT | routes.py:140 |
| POST | /refresh-token | bearer | {refresh_token} | Обновить access | routes.py:57 |
| POST | /remove-from-pending/ | нет | {product_id} | Удалить из очереди апрува | routes.py:25 |
| GET | /get-user-token/{user_id} | нет | — | Получить токен по user_id | routes.py:42 |
| PUT | /users/promote/{user_id} | bearer (superadmin) | — | Сделать суперадмином | routes.py:167 |
| GET | /users/ | bearer (superadmin) | — | Список юзеров | routes.py:218 |
| PUT | /users/edit/{user_id} | bearer | UserUpdate | Редактировать юзера | routes.py:248 |
| DELETE | /users/delete/{user_id} | bearer | — | Удалить юзера | routes.py:308 |
| GET | /get-pending-products/ | bearer? | — | Очередь товаров на апрув (Redis) | routes.py:353 |
| GET | /user_name/{user_id} | нет | — | Имя по user_id | routes.py:399 |

### UI (Jinja, `auth_service/main.py`) — потенциальные клоны БАГ-01
| Метод | Путь | Где |
|---|---|---|
| GET | / | main.py:66 (RedirectResponse → /login) |
| GET | /products | main.py:71 |
| GET | /suppliers | main.py:76 |
| GET | /warehouses | main.py:81 |
| GET | /pending-approval | main.py:86 |
| GET | /user-list | main.py:91 |
| GET | /orders | main.py:96 |
| GET | /cart | main.py:101 |
| GET | /shipments | main.py:106 |
| GET | /warehouses_detail/{warehouse_id} | main.py:111 |
| GET | /chat-ui | main.py:122 |
| GET | /admin_orders | main.py:128 |

### Системные (auth, не в основном Swagger)
| Метод | Путь | Назначение |
|---|---|---|
| POST | /verify-token | Проверка токена (внутренний) — main.py:154 |
| POST | /verify-token-with-admin | Проверка токена + флаг superadmin — main.py:170 |
| GET | /check-superadmin | Проверка superadmin (Bearer) — main.py:205 |

## products_service (http://localhost:8002) — все требуют Bearer

| Метод | Путь | Назначение |
|---|---|---|
| GET/POST | /products/ | список / создать |
| GET/PUT/PATCH/DELETE | /products/{product_id} | CRUD |
| GET | /search_products/?name=... | поиск |
| GET/POST | /suppliers/ | список / создать |
| GET/PATCH/DELETE | /suppliers/{supplier_id} | CRUD |
| GET | /search_suppliers/?name=... | поиск |
| GET/POST | /warehouses/ | список / создать |
| GET/PATCH/DELETE | /warehouses/{warehouse_id} | CRUD |
| GET | /productinwarehouses/{warehouse_id} | список в складе |
| GET | /productinwarehouses/{warehouse_id}/products | с фильтрами |
| POST | /productinwarehouses | добавить |
| PUT/DELETE | /productinwarehouses/{product_id} | обновить/удалить |
| POST | /upload | multipart изображение |

## orders_service (http://localhost:8003)
- Только GraphQL endpoint `POST /graphql` (схема — strawberry). См. `inventory/graphql_schema.json`

## chat_service (http://localhost:8004) — все требуют Bearer
| Метод | Путь | Назначение |
|---|---|---|
| GET | /chats/ | список чатов юзера |
| POST | /chats/ | создать чат |
| PATCH | /chats/add_user | добавить юзера |
| GET | /chats/{chat_id} | получить чат |
| GET | /chats/{chat_id}/messages | сообщения |
| POST | /chats/{chat_id}/messages | отправить |
| WS | /ws/... | WebSocket (не в скоупе curl) |
