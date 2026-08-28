# 📺 YouTube Sync

Собирает каталог видео из плейлистов YouTube (через Data API), сохраняет JSON и локальные превью. Веб-интерфейс показывает карточки с фильтром по плейлистам.

---

## ✨ Возможности

- **📋 CLI** — выгрузка одного или нескольких плейлистов в JSON
- **🌐 Веб-интерфейс** (Sinatra + Slim) — просмотр каталога; админка для выбора плейлистов и фоновой сборки каталога (прогресс, статус)
- **🖼 Локальные превью** — скачивание maxres-картинок в `data/thumbnails/`, повторно не качаются
- **📅 Человекочитаемые даты**, фильтр по плейлистам, дедупликация видео при просмотре «Все»

---

## 🔐 Безопасность

- **Не коммитьте API-ключ.** Храните его в `.env.local` (файл в `.gitignore`).
- Если ключ когда-то попадал в репозиторий — **отзовите/перевыпустите** его в [Google Cloud Console](https://console.cloud.google.com/apis/credentials).

---

## 🚀 Установка

1. Установите зависимости:
  ```bash
   bundle install
  ```
2. Создайте `.env.local` в корне проекта:
  ```bash
   YOUTUBE_API_KEY="ваш_ключ"
   PLAYLIST_IDS="PLxxx,PLyyy"
   YOUTUBE_CHANNEL_ID="UCxxxx..."
   ADMIN_USERNAME="admin"
   ADMIN_PASSWORD="надёжный_пароль"
  ```
  - `YOUTUBE_API_KEY` — обязателен для API и веба
  - `PLAYLIST_IDS` — для CLI (список плейлистов через запятую)
  - `YOUTUBE_CHANNEL_ID` — для админки (список плейлистов канала)
  - `ADMIN_USERNAME` / `ADMIN_PASSWORD` — доступ к `/admin` (HTTP Basic Auth)
  - `SESSION_SECRET` — секрет сессии для CSRF (в production обязателен стабильный ключ)

---

## 📖 Использование

### CLI

- Записать каталог в файл (по умолчанию в `data/`):
  ```bash
  ./bin/youtube_sync --out data/catalog.json
  ```
- Несколько плейлистов:
  ```bash
  ./bin/youtube_sync --playlist PLxxx --playlist PLyyy --out data/catalog.json
  ```
- Справка по опциям:
  ```bash
  ./bin/youtube_sync --help
  ```

### Веб-сервер

- Запуск:
  ```bash
  ./bin/server
  # или
  bundle exec rackup -p 4567
  ```
- Откройте в браузере:

  | Страница           | Описание                                                                          |
  | ------------------ | --------------------------------------------------------------------------------- |
  | `/`                | Каталог видео (последний `catalog-*.json`), фильтр по плейлистам                  |
  | `/admin`           | Админка (Basic Auth): выбор плейлистов, фоновый сбор с прогрессом                 |
  | `/health`          | JSON-статус сервиса: `ok` / `degraded` / `error` (для Docker и мониторинга)       |

- По умолчанию `/` подхватывает **последний по времени** файл `data/catalog-*.json`.
- Старый путь `/catalog` перенаправляет на `/`.
- Сбор каталога в админке идёт в фоне: прогресс-бар, сообщение об успехе или ошибке.

### Тесты

```bash
./bin/test    # Minitest (12 тестов)
./bin/smoke   # дымовой тест HTTP-маршрутов
```

---

## 🐳 Docker (production)

### Быстрый старт на сервере

1. Склонируйте репозиторий и перейдите в каталог проекта.
2. Создайте `.env` из примера и заполните секреты:
   ```bash
   cp .env.production.example .env
   nano .env
   ```
3. Подготовьте каталог данных (сохраняется между перезапусками):
   ```bash
   mkdir -p data/thumbnails data/playlists
   ```
   Если каталог уже есть локально — скопируйте его на сервер в `./data`.
4. Соберите и запустите:
   ```bash
   docker compose up -d --build
   ```
5. Откройте `http://<IP-сервера>:4567` (или порт из `HOST_PORT` в `.env`).

Первый запуск без `data/catalog-*.json` покажет 404 на главной — соберите каталог через `/admin`.

### Полезные команды

```bash
docker compose logs -f web      # логи
docker compose restart web      # перезапуск
docker compose down             # остановка
docker compose up -d --build    # обновление после git pull
```

### HTTPS (nginx на хосте)

Пример проксирования — `docker/nginx.conf.example`. Типичная схема:

1. Контейнер слушает `127.0.0.1:4567` (в `.env`: `HOST_PORT=4567`).
2. Nginx на хосте проксирует `example.com` → `127.0.0.1:4567`.
3. Сертификат — `certbot --nginx`.

### Переменные окружения

| Переменная | Описание |
| ---------- | -------- |
| `YOUTUBE_API_KEY` | Ключ YouTube Data API |
| `YOUTUBE_CHANNEL_ID` | ID канала для админки |
| `ADMIN_USERNAME` / `ADMIN_PASSWORD` | Доступ к `/admin` |
| `SESSION_SECRET` | Секрет сессии для CSRF (обязателен в production) |
| `HOST_PORT` | Порт на хосте (по умолчанию `4567`) |
| `PLAYLIST_IDS` | Для CLI внутри контейнера (опционально) |

Данные (`data/`) монтируются как volume — каталоги, превью и JSON не теряются при обновлении образа.

---

## 📁 Структура данных

- **Каталоги** — `data/catalog-YYYYMMDD-HHMMSS.json`
- **Плейлисты по отдельности** — `data/playlists/{playlist_id}.json`
- **Превью** — `data/thumbnails/{video_id}.jpg`

### Формат JSON-каталога

- `generated_at` — дата/время сборки (ISO8601)
- `playlists` — массив ID плейлистов
- `playlists_meta` — id, title, file для каждого плейлиста
- `items` — массив карточек видео:
  - `video_id`, `playlist_id`, `title`, `published_at`, `duration`, `duration_seconds`
  - `thumbnail_cached` — локальное превью есть в `data/thumbnails/` (опционально)
  - `thumbnails`, `watch_url`, `unavailable` и др.

---

## 🛠 Стек

- Ruby
- YouTube Data API v3 (`google-apis-youtube_v3`)
- Sinatra, Slim, Puma
- dotenv (`.env.local`)

