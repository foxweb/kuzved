# 📺 YouTube Sync

Собирает каталог видео из плейлистов YouTube (через Data API), сохраняет JSON и локальные превью. Веб-интерфейс показывает карточки с фильтром по плейлистам.

---

## ✨ Возможности

- **📋 CLI** — выгрузка одного или нескольких плейлистов в JSON
- **🌐 Веб-интерфейс** (Sinatra + Slim) — просмотр каталога, выбор плейлистов канала и сбор каталога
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
   ```

   - `YOUTUBE_API_KEY` — обязателен для API и веба
   - `PLAYLIST_IDS` — для CLI (список плейлистов через запятую)
   - `YOUTUBE_CHANNEL_ID` — для страницы «Плейлисты канала» в вебе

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

  | Страница | Описание |
  |----------|----------|
  | `/` | Главная: дата последней синхронизации, ссылка в каталог |
  | `/catalog` | Карточки видео (по умолчанию — последний собранный каталог), фильтр по плейлистам |
  | `/channel/playlists` | Список плейлистов канала, выбор и сбор каталога |

- По умолчанию `/catalog` подхватывает **последний по времени** файл `data/catalog-*.json`.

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
  - `thumbnails`, `watch_url`, `unavailable` и др.

---

## 🛠 Стек

- Ruby
- YouTube Data API v3 (`google-api-client`)
- Sinatra, Slim, Puma
- dotenv (`.env.local`)
