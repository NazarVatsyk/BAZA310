# Driving Exam Booking Database

Фінальний командний проєкт з курсу «Бази даних» (KSE): база даних для процесу запису на іспити
в сервісних центрах МВС.

Умови проєкту: [VRudenko-KSE/databases_final_project](https://github.com/VRudenko-KSE/databases_final_project).

## Середовище

- PostgreSQL 18.6 (Docker)
- pgAdmin 4 (Docker, опційно)

### Запуск

```powershell
Copy-Item .env.example .env
docker compose up -d --wait
```

| Сервіс | Адреса | Логін |
| --- | --- | --- |
| PostgreSQL | `127.0.0.1:55434`, база `driving_exams` | `student` / пароль з `.env` |
| pgAdmin | <http://127.0.0.1:55052> | `student@course.local` / пароль з `.env` |

Підключення через psql у контейнері:

```powershell
docker compose exec db psql -U student -d driving_exams
```

### Скидання бази

Скрипти з `sql/init/` виконуються автоматично (в алфавітному порядку) лише при першому старті з порожнім томом.
Щоб перестворити базу з нуля:

```powershell
docker compose down -v
docker compose up -d --wait
```

Будь-який файл із `sql/` доступний у контейнері як `/sql/...`, наприклад:

```powershell
docker compose exec db psql -U student -d driving_exams -f /sql/queries.sql
```

## Структура

| Шлях | Призначення |
| --- | --- |
| `compose.yaml` | PostgreSQL + pgAdmin |
| `sql/init/` | Схема та синтетичні дані (`01-schema.sql`, `02-data.sql`, …) — запускаються при ініціалізації |
| `sql/` | Запити, транзакції, перевірки правил, експерименти з індексами |
| `docs/` | Звіт, діаграма моделі, джерела, AI disclosure |

## Команда

| Учасник | Відповідальність |
| --- | --- |
| | |
