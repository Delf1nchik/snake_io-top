# Snake.io API

Rails API использует PostgreSQL для аккаунтов и результатов матчей. В development состояние комнат хранится в памяти процесса, а фоновые задачи выполняются async-очередью Rails; Redis и Sidekiq для локального запуска не нужны. В production по умолчанию используются Redis и Sidekiq.

## Запуск

Из корня репозитория запустите настроенный локальный PostgreSQL:

```powershell
.\scripts\postgres.ps1 start
```

В каталоге `backend` выполните:

```powershell
bundle install
bin/rails db:prepare
bin/rails db:seed
bin/rails server
```

Тесты моделей, игрового цикла и API запускаются командой `bin/rails test` из каталога `backend`.

Чтобы явно включить Redis и Sidekiq в development, задайте `GAME_STORE_ADAPTER=redis` и `ACTIVE_JOB_QUEUE_ADAPTER=sidekiq`. `REDIS_URL` задаёт Redis для очереди, а `GAME_REDIS_URL` — Redis для игровых комнат. PostgreSQL настраивается через `config/database.yml`; production использует `SNAKE_DB_USERNAME` и `SNAKE_DB_PASSWORD`.

## Структура

- `db/migrate` — таблицы пользователей, матчей и скинов.
- `app/services/game` — комната, тик игрового цикла, физика змей, ИИ ботов и Redis-хранилище.
- `app/controllers/api/v1` — REST API и проверка JWT.
- `app/jobs/record_match_job.rb` — сохранение результата и начисление опыта.
