# Snake.io API

Rails API использует PostgreSQL для аккаунтов и результатов матчей, Redis для состояния комнат и Sidekiq для фонового сохранения завершённых игр.

## Запуск

Из корня репозитория запустите настроенный локальный PostgreSQL:

```powershell
.\scripts\postgres.ps1 start
```

Затем поднимите Redis на `localhost:6379`, в каталоге `backend` выполните:

```powershell
bundle install
bin/rails db:prepare
bin/rails db:seed
bin/rails server
```

В отдельном окне из `backend` запустите обработчик:

```powershell
bundle exec sidekiq
```

Тесты моделей, игрового цикла и API запускаются командой `bin/rails test` из каталога `backend`.

`REDIS_URL` задаёт Redis для очереди Sidekiq (по умолчанию база `0`), а `GAME_REDIS_URL` — Redis для игровых комнат (по умолчанию база `1`). PostgreSQL настраивается через `config/database.yml`; production использует `SNAKE_DB_USERNAME` и `SNAKE_DB_PASSWORD`.

## Структура

- `db/migrate` — таблицы пользователей, матчей и скинов.
- `app/services/game` — комната, тик игрового цикла, физика змей, ИИ ботов и Redis-хранилище.
- `app/controllers/api/v1` — REST API и проверка JWT.
- `app/jobs/record_match_job.rb` — сохранение результата и начисление опыта.
