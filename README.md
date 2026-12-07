# Snake.io

Сейчас готов блок авторизации: регистрация, вход, профиль и выход.

## База

Локальный PostgreSQL проекта лежит в `.pgdata` (порт `5434`, роль `snake`, пароль `snake_dev`). Системные кластеры на 5432 и 5433 не используются.

```powershell
.\scripts\postgres.ps1 start
```

## API

```powershell
cd backend
bundle install
bin/rails db:prepare
bin/rails server
```

- `POST /api/v1/auth/register`
- `POST /api/v1/auth/login`
- `DELETE /api/v1/auth/logout`
- `GET /api/v1/profile`

## Клиент

```powershell
cd frontend
npm install
npm run dev
```

Откройте http://localhost:5173. Токен лежит в `localStorage` (`snake_io_token`), поэтому обновление страницы не сбрасывает вход. Кнопка «Выйти» увеличивает версию сессии на сервере, и старый JWT больше не принимается.
