# Живое обновление таблицы лидеров

Глобальная таблица лидеров обновляется, пока пользователь остаётся на странице `/leaderboard`. После сохранения матча открытые сессии получают запись игрока с лучшим счётом, общим количеством убийств и текущим уровнем. Браузер обновляет топ-20 без перезагрузки страницы. Для [игрового состояния GameV2](game-websocket.md) используется отдельный канал `GameV2Channel`.

## Технологии и файлы

| Файл | Роль |
|---|---|
| [LeaderboardController](../backend/app/controllers/api/v1/leaderboard_controller.rb) и [Leaderboard](../backend/app/services/leaderboard.rb) | `GET /api/v1/leaderboard` возвращает исходный топ-20 из PostgreSQL. Игроки сортируются по лучшему счёту по убыванию, при равенстве — по ID по возрастанию. |
| [ApplicationCable::Connection](../backend/app/channels/application_cable/connection.rb) и [JsonWebToken](../backend/app/services/json_web_token.rb) | Проверяют JWT, срок его действия и версию сессии. WebSocket приходит на `/cable`. Браузер предлагает `actioncable-v1-json` и `bearer.<JWT>` в заголовке `Sec-WebSocket-Protocol`. Токен не включается в URL. |
| [LeaderboardChannel](../backend/app/channels/leaderboard_channel.rb) и [SessionsController](../backend/app/controllers/api/v1/sessions_controller.rb) | Канал повторно проверяет версию сессии и подписывает клиента на поток `leaderboard`. При передаче события проверяет срок действия JWT. При выходе Rails меняет версию сессии и отправляет команду отключить открытые соединения этого пользователя. |
| [GameV2::ResultsWorker](../backend/app/services/game_v2/results_worker.rb), [RecordMatchJob](../backend/app/jobs/record_match_job.rb) и [Match](../backend/app/models/match.rb) | Обработчик забирает итог матча, задача сохраняет результаты и награды в одной транзакции. `Match#publish_leaderboard_entry` запускается после фиксации транзакции и публикует свежую запись игрока. |
| [cable.yml](../backend/config/cable.yml) | Настраивает Redis Pub/Sub для Action Cable в development и production. Rails и процесс сохранения результатов должны использовать одинаковые `CABLE_REDIS_URL` и `CABLE_CHANNEL_PREFIX`, если они заданы. В тестах используется адаптер Action Cable `test`. |
| [leaderboard.ts](../frontend/src/api/leaderboard.ts) и [LeaderboardPage](../frontend/src/pages/LeaderboardPage.tsx) | Загружают рейтинг по REST, открывают WebSocket и отправляют `subscribe` после сообщения `welcome`. Событие меняет запись в кэше TanStack Query, после чего React обновляет таблицу. |

## От завершения матча до обновления рейтинга

```mermaid
sequenceDiagram
    participant UI as Страница рейтинга
    participant API as Rails REST API
    participant WS as Rails Action Cable
    participant Pub as Redis Pub/Sub
    participant G as Game Runner
    participant Q as Redis GameV2
    participant W as Обработчик результатов
    participant DB as PostgreSQL

    UI->>API: GET /api/v1/leaderboard с JWT
    API->>DB: Чтение топ-20
    API-->>UI: Изначальный рейтинг
    UI->>WS: WebSocket с JWT в подпротоколе
    WS->>DB: Проверка пользователя и версии сессии
    WS-->>UI: welcome
    UI->>WS: subscribe на LeaderboardChannel
    WS->>Pub: Подписка на поток leaderboard
    WS-->>UI: confirm_subscription
    Note over UI,API: После подтверждения подписки браузер перечитывает рейтинг по REST

    G->>Q: Конец матча и постановка результата в очередь
    W->>Q: Чтение результата
    W->>DB: Запись матча и начисление наград
    DB-->>W: Транзакция зафиксирована
    W->>DB: Чтение обновлённых показателей игрока
    W->>Pub: Публикация записи игрока
    Pub-->>WS: Событие leaderboard
    WS-->>UI: Запись игрока по WebSocket
    Note over UI: Обновление записи по ID, сортировка и отображение топ-20
    W->>Q: Подтверждение обработки результата
```

Первая загрузка по REST и открытие WebSocket могут выполняться одновременно. Если событие приходит во время загрузки, страница учитывает его при объединении данных. Изменения объединяются по ID игрока. Для уровня, лучшего счёта и количества убийств сохраняется максимум, чтобы запоздавшее событие не уменьшило показатели.

### Разрыв соединения и уход со страницы

- Если сокет закрылся или в течение 12 секунд по нему не пришло ни одного сообщения, клиент повторно подключается. Интервал между попытками растёт с 1 секунды до 15 секунд. После подтверждения подписки счётчик попыток сбрасывается, а REST-запрос восполняет данные, пропущенные во время разрыва. Redis Pub/Sub не воспроизводит прошлые события.
- При отказе в подписке или получении команды сервера `disconnect` с `reconnect: false` клиент прекращает попытки. При уходе со страницы React вызывает функцию очистки. Она отменяет таймеры, отправляет `unsubscribe` по открытому соединению и закрывает сокет.

## Профильные автотесты

| Файл | Что проверяют |
|---|---|
| [connection_test.rb](../backend/test/channels/application_cable/connection_test.rb) | Допуск действующего JWT. Отказ без токена и с неверным, просроченным или отозванным JWT. |
| [leaderboard_channel_test.rb](../backend/test/channels/leaderboard_channel_test.rb) | Подписка на поток, удаление потока при отписке, отказ для устаревшей сессии. |
| [api_v1_leaderboard_test.rb](../backend/test/integration/api_v1_leaderboard_test.rb) | Защита REST-запроса, расчёт счёта и убийств, порядок при равном счёте и ограничение топ-20. |
| [record_match_job_test.rb](../backend/test/jobs/record_match_job_test.rb) | Публикация события при записи результата, отсутствие повторной публикации при повторном задании и отсутствие события при откате транзакции. |

Из каталога `backend`, после настройки `RAILS_ENV=test` и `DATABASE_URL` на [изолированную тестовую PostgreSQL](models-and-tests.md#запуск-тестов):

```powershell
bundle exec ruby bin/rails test test/channels/application_cable/connection_test.rb test/channels/leaderboard_channel_test.rb test/integration/api_v1_leaderboard_test.rb
bundle exec ruby bin/rails test test/jobs/record_match_job_test.rb -n '/persists_the_match_and_awards_XP_once|a_balance_failure_rolls_back_the_saved_match/'
```

Для этих тестов Redis запускать не нужно. Они проверяют серверный контракт Action Cable. Для проверки реальной доставки через Redis, повторного соединения браузера и обновления таблицы нужен запущенный контур разработки.

В контрольном запуске на временной PostgreSQL прошли **8 профильных тестов и 27 утверждений**, без ошибок, падений и пропусков. Повторный браузерный прогон в рамках этой проверки не выполнялся.

## Демонстрация в двух браузерных сессиях

1. Запустите приложение по [командам README](../README.md#gamev2-на-windows-11), включая Redis, Game Runner и обработчик результатов. Для наглядности используйте чистую демонстрационную базу или игрока, который попадёт в топ-20.
2. Откройте главное меню в двух независимых сессиях браузера, например в обычном и приватном окнах. Войдите под разными аккаунтами. В сессии Б откройте «Таблицу лидеров» и дождитесь статуса «Рейтинг обновляется».
3. В сессии А начните матч, наберите очки и завершите матч столкновением. Обычный выход в меню не записывает результат. Дождитесь награды на экране завершения.
4. Покажите, что в открытой сессии Б обновился лучший счёт или позиция игрока А. Для уже учтённого игрока нужен счёт выше его прошлого рекорда либо изменение другого показателя рейтинга. В DevTools → Network → WS можно увидеть сообщение канала `LeaderboardChannel` в соединении `/cable`.
5. Для демонстрации восстановления включите режим Offline в DevTools сессии Б. Дождитесь, пока статус сменится на «Подключение к обновлениям…», затем сохраните ещё один результат в сессии А. Верните сессию Б в Online. После переподключения проверьте статус и данные без перезагрузки.
6. Вернитесь из рейтинга в главное меню в сессии Б. Соединение закроется. Повторный вход в рейтинг создаст новую подписку.
