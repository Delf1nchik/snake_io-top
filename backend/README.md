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

## GameV2

Из каталога `backend` примените миграции командой `bundle exec ruby bin/rails db:migrate`.
Запустите Rails, Game Runner и обработчик итогов в отдельных терминалах PowerShell.
Все три процесса используют `GAME_V2_REDIS_URL` (по умолчанию `redis://127.0.0.1:6379/0`).

```powershell
bundle exec ruby bin/game_v2_runner
```

```powershell
bundle exec ruby bin/rails server
```

```powershell
bundle exec ruby bin/game_v2_results
```

Обработчик итогов вызывает `RecordMatchJob` и подтверждает запись в очереди Redis после коммита PostgreSQL.
Для сохранности ожидающих итогов при перезапуске Redis включите персистентность Redis.

Для установленного Redis в Ubuntu WSL оставьте открытым терминал Ubuntu и проверьте `redis-cli ping` в нём.
Game Runner выводит JSON-метрики каждые 10 секунд и останавливается по Ctrl+C. При перезапуске Runner активные матчи завершаются.
Завершённая комната отдаёт последний снимок владельцу до истечения TTL или выхода из комнаты. Управление в ней возвращает HTTP 410.

Используйте JWT в `Authorization: Bearer …`. `POST /api/v2/game/start` возвращает `room_id`.
Под `/api/v2/game/:room_id` доступны `POST /input` с полями `angle` и `sequence`, `GET /state?after_tick=N` и `POST /leave`.
Первый снимок можно запросить без `after_tick`. HTTP 204 означает, что нового снимка пока нет. Время снимка `time_ms` отсчитывается от начала симуляции комнаты.
Метод `GET /result` возвращает сохранённый результат и начисленные награды владельцу комнаты. HTTP 202 означает, что итог ожидает записи.

Для тестов с реальным Redis задайте `GAME_V2_REDIS_TEST_URL` и запустите `bundle exec ruby bin/rails test test/integration/api_v2_game_flow_test.rb`.
Для HTTP-замера задайте `GAME_V2_TOKEN` с JWT отдельного тестового пользователя без активной комнаты и выполните `ruby benchmark/game_v2_http.rb`.
Для воспроизведения замера в Windows перед запуском Rails задайте в его терминале `$env:GAME_V2_BENCH='1'`. В этом режиме изменения кода требуют перезапуска Rails.
После входа в Vite откройте `/game-v2?debug=1` для просмотра частоты кадров, тиков, снимков и коррекции движения.
Скрипт ведёт матч 35 секунд, а длительности серверных шагов и пропуски тиков выводит Game Runner.

## Таблица лидеров

Страница `/leaderboard` загружает топ-20 по HTTP, а канал `/cable` передаёт изменения отдельных игроков после сохранения матча.
Rails и обработчик итогов должны использовать тот же `CABLE_REDIS_URL` и `CABLE_CHANNEL_PREFIX`. По умолчанию используется `REDIS_URL`, а при его отсутствии — `redis://127.0.0.1:6379/1`.

Vite проксирует `/cable` в Rails на порту 3000. Для другого адреса клиента укажите `ACTION_CABLE_ALLOWED_ORIGINS` в Rails через запятую. Если WebSocket обслуживается по отдельному адресу, задайте `VITE_CABLE_URL` во frontend.
