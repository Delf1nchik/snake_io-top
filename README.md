# Snake.io

## База данных

[Схема PostgreSQL и ER-диаграмма](docs/database.md) описывают таблицы, ключи и связи, а также распределение данных между PostgreSQL, Redis и Game Runner.

[Модели и автотесты](docs/models-and-tests.md) описывают проверки, бизнес-логику и запуск серверных тестов в изолированной базе.

## Сценарий игры и интеграционные тесты

- [Happy path GameV2](docs/happy-path.md) описывает путь от регистрации до матча с купленным скином и содержит инструкцию для демонстрации.
- [Интеграционные тесты](docs/integration-tests.md) описывают покрытие, запуск и результаты проверок.
- [Живое обновление рейтинга](docs/live-updates.md) описывает Action Cable и сценарий демонстрации в двух браузерных сессиях.
- [GameV2 через WebSocket](docs/game-websocket.md) объясняет доставку снимков, управление, восстановление связи и проверку в Chrome и Codespaces.

## UI Kit

[Каталог компонентов](http://localhost:5173/ui-kit) доступен без авторизации. Ссылка находится внизу главного меню. Для просмотра достаточно запустить frontend. В каталоге можно заполнить формы, проверить состояния кнопок, просмотреть и условно купить скин, открыть экран результата матча. Все действия используют локальные демонстрационные данные.

- `frontend/src/pages/UiKitPage.tsx` содержит разделы и демонстрационные данные.
- `frontend/src/components/` содержит общие компоненты форм, профиля, навигации, рейтинга, магазина и игровых панелей.
- `frontend/src/index.css` содержит палитру и общие стили, которые использует приложение.

## GameV2 на Windows 11

Команды выполняются в PowerShell из корня репозитория. Нужны PostgreSQL 17 с уже настроенным кластером `.pgdata` на 5434, Ruby с Bundler, Node.js и Redis в Ubuntu WSL 2. При первой установке зависимостей выполните `bundle install` в backend и `npm.cmd ci` в frontend.

### 1. PostgreSQL и Redis

```powershell
.\scripts\postgres.ps1 status
.\scripts\postgres.ps1 start
wsl.exe -d Ubuntu -- sudo service redis-server start
wsl.exe -d Ubuntu -- redis-cli ping
wsl.exe -d Ubuntu
```

Оставьте WSL открытой. Redis должен ответить PONG. Повторный start для работающей базы только проверяет её. Используйте обычный терминал Windows под учётной записью владельца кластера. В песочнице процесс и порт могут быть не видны.

### 2. Rails API и Action Cable

```powershell
cd backend
bundle exec ruby bin/rails db:migrate db:seed
bundle exec ruby bin/rails server -b 127.0.0.1 -p 3000
```

Миграция нужна для инвентаря. Повторный seed обновляет цены и цвета восьми скинов по имени, сохраняя покупки. Перед миграцией ценной базы сделайте резервную копию.

### 3. Симуляция

```powershell
cd backend
bundle exec ruby bin/game_v2_runner
```

### 4. Сохранение результатов и наград

```powershell
cd backend
bundle exec ruby bin/game_v2_results
```

### 5. Клиент

```powershell
cd frontend
npm.cmd run dev
```

Откройте [меню](http://localhost:5173/). Для диагностики есть [арена с метриками](http://localhost:5173/game-v2?debug=1). Игра и глобальный рейтинг используют разные каналы Action Cable на `/cable`. REST открывает и закрывает комнату. Sidekiq для GameV2 не требуется.

После перехода на эту ветку перезапустите Rails, Game Runner, обработчик результатов и Vite. Для трёх серверных процессов используйте одинаковые `GAME_V2_REDIS_URL`, `RAILS_ENV` и `CABLE_CHANNEL_PREFIX`. Для `CABLE_REDIS_URL` нужен тот же сервер Redis, что и для GameV2. Номера баз могут различаться. Локальные настройки по умолчанию уже согласованы.

## Если база не отвечает

1. Запустите `.\scripts\postgres.ps1 status` в обычном PowerShell. Проверьте одновременно статус кластера и ответ на 5434. Если сервер ещё восстанавливается, дождитесь готовности. Если порт занят посторонним процессом, уточните владельца командой `Get-NetTCPConnection -LocalPort 5434 -State Listen`.
2. При остановленном сервере и свободном порте выполните `.\scripts\postgres.ps1 start` один раз. Путь к новому журналу печатается перед запуском. Проверяйте последние строки в `backend/log/postgres-*.log`, для старых запусков — `.pgdata/server.log`. После тайм-аута снова проверьте status.
3. При sharing violation или Permission denied проверьте, какой процесс удерживает файл, через монитор ресурсов Windows. Закройте свои просмотрщики журнала. При ошибке общей памяти проверьте процессы postgres и статус после штатной перезагрузки Windows. Не удаляйте postmaster.pid и файлы данных, не меняйте ACL, не запускайте initdb поверх кластера. При повторном сбое сохраните журнал для диагностики.
4. Если база готова, а Rails получает Connection refused, проверьте `DATABASE_URL` в терминале Rails и доступ к 127.0.0.1:5434. Для планового завершения сначала закройте приложения, затем используйте `.\scripts\postgres.ps1 stop` только для своего кластера.
