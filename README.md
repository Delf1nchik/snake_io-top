# Snake.io

Игра начинается с регистрации и авторизации. После входа игрок попадает в главное меню, может открыть профиль и статистику или запустить матч с ботами.

## Локальный запуск

Локальный PostgreSQL проекта хранится в `.pgdata` и слушает порт `5434`. Проект использует роль `snake` с паролем `snake_dev`; системные PostgreSQL на портах `5432` и `5433` не затрагиваются.

```powershell
.\scripts\postgres.ps1 start
```

Запустите Redis на `localhost:6379`. По умолчанию игровые комнаты используют базу Redis `1`, а очередь Sidekiq — базу `0`. При необходимости задайте `GAME_REDIS_URL` и `REDIS_URL` отдельно.

В первом окне:

```powershell
cd backend
bundle install
bin/rails db:prepare
bin/rails db:seed
bin/rails server
```

Во втором окне обработчик фоновых задач:

```powershell
cd backend
bundle exec sidekiq
```

В третьем окне запустите клиент:

```powershell
cd frontend
npm install
npm run dev
```

Откройте http://localhost:5173. JWT хранится в `localStorage` под ключом `snake_io_token`; выход увеличивает версию сессии и отзывает ранее выданный токен.

## API

Защищённые маршруты принимают `Authorization: Bearer <JWT>`.

- `POST /api/v1/auth/register` — регистрация и выдача токена.
- `POST /api/v1/auth/login` — вход.
- `DELETE /api/v1/auth/logout` — отзыв текущей сессии.
- `GET /api/v1/profile` — профиль, сводная статистика и последние матчи.
- `GET /api/v1/skins` — доступные расцветки.
- `POST /api/v1/game/start` — новая комната и начальный снапшот.
- `POST /api/v1/game/input` — угол поворота в радианах и флаг ускорения.
- `GET /api/v1/game/state` — текущий снапшот.

Игровой сервер симулирует поле 20 раз в секунду. Клиент получает снапшоты HTTP-запросами каждые 100 мс и сглаживает движение через `requestAnimationFrame`; WebSockets не используются. После смерти Sidekiq сохраняет матч и начисляет XP идемпотентной фоновой задачей.
