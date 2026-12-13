# 📺 YouTube Sync

Собирает каталог видео из плейлистов YouTube (через Data API), сохраняет JSON и локальные превью. Веб-интерфейс показывает карточки с фильтром по плейлистам.

---

## ✨ Возможности

- **📋 CLI** — выгрузка одного или нескольких плейлистов в JSON
- **🌐 Веб-интерфейс** (Sinatra + Slim) — просмотр каталога; админка для выбора плейлистов и фоновой сборки каталога (прогресс, статус)
- **🖼 Локальные превью** — скачивание maxres-картинок в `data/thumbnails/` (параллельно, с лимитом потоков); если JPG уже есть — повторно не качается
- **🧹 Orphan-превью** — отдельная команда чистки файлов, которых нет в последнем каталоге
- **📅 Человекочитаемые даты**, фильтр по плейлистам, дедупликация видео при просмотре «Все»

---

## 🔐 Безопасность

- **Не коммитьте API-ключ.** Храните его в `.env.local` (файл в `.gitignore`).
- Если ключ когда-то попадал в репозиторий — **отзовите/перевыпустите** его в [Google Cloud Console](https://console.cloud.google.com/apis/credentials).
- **CSRF:** `POST /admin/catalog` защищён `Rack::Protection::AuthenticityToken` с реакцией `deny` (без валидного токена — 403).
- **`SESSION_SECRET`:** в production обязателен стабильный секрет (≥ 64 байт); без него приложение не стартует. В production cookie сессии ставится с `Secure` и `SameSite=Lax`.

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
- Orphan-превью (dry-run по умолчанию; `--delete` удаляет):
  ```bash
  ./bin/youtube_sync --prune-thumbnails
  ./bin/youtube_sync --prune-thumbnails --delete
  ```
  После успешной сборки каталога из админки prune с `--delete` запускается отдельно в фоне (отключить: `YOUTUBE_SYNC_SKIP_PRUNE=1`).



### Веб-сервер

- Запуск:
  ```bash
  ./bin/server
  # или
  bundle exec rackup -p 4567
  ```
- Откройте в браузере:

  | Страница  | Описание                                                                    |
  | --------- | --------------------------------------------------------------------------- |
  | `/`       | Каталог видео (последний `catalog-*.json`), фильтр по плейлистам            |
  | `/admin`  | Админка (Basic Auth): выбор плейлистов, фоновый сбор с прогрессом           |
  | `/health` | JSON-статус сервиса: `ok` / `degraded` / `error` (для Docker и мониторинга) |

- По умолчанию `/` подхватывает **последний по времени** файл `data/catalog-*.json`.
- Старый путь `/catalog` перенаправляет на `/`.
- Сбор каталога в админке идёт в отдельном процессе (`Process.spawn` → `bin/youtube_sync --build-catalog`): прогресс-бар, сообщение об успехе или ошибке.
- Выбор плейлистов в админке запоминается в `data/.last-playlist-selection.json`.



### Тесты

```bash
./bin/test              # Minitest
bundle exec rubocop     # стиль кода
./bin/smoke             # дымовой тест HTTP-маршрутов
```

CI (GitHub Actions) запускает `./bin/test` и RuboCop на push/PR.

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
4. Запустите контейнер из образа Docker Hub:
  ```bash
   docker compose pull
   docker compose up -d
  ```
5. Проверьте, что контейнер отвечает локально:
  ```bash
   curl -fsS http://127.0.0.1:4567/health
  ```
   Снаружи порт 4567 не слушается (bind на `127.0.0.1`) — доступ через nginx и домен.

Первый запуск без `data/catalog-*.json` покажет 404 на главной — соберите каталог через `/admin`.

### Обновить на сервере

После `docker push foxweb/youtube-sync:latest` на сервере:

```bash

docker compose down && docker compose pull && docker compose up -d
curl -fsS http://127.0.0.1:4567/health
```

```bash
docker compose ps              # статус
docker compose logs -f web     # логи
docker compose restart web     # перезапуск без смены образа
```



### HTTPS (nginx на хосте)

Контейнер слушает только `127.0.0.1:4567`. Nginx на хосте принимает 80/443 и проксирует на upstream. Готовый конфиг: `docker/nginx.conf.example`.

#### 1. DNS

A-запись `cat.58region.ru` → IP сервера. Проверка:

```bash
dig +short A cat.58region.ru
# должен совпасть с IP сервера
```

#### 2. Контейнер только на localhost

В `docker-compose.yml` порт уже привязан к loopback: `127.0.0.1:4567:4567`. После смены маппинга:

```bash
docker compose up -d
curl -fsS http://127.0.0.1:4567/health
```

#### 3. Nginx и сайт

На Ubuntu:

```bash
sudo apt update
sudo apt install -y nginx certbot python3-certbot-nginx
```

Если мешает дефолтный сайт:

```bash
sudo rm -f /etc/nginx/sites-enabled/default
```

Скопируйте конфиг из репозитория (или создайте файл вручную):

```bash
sudo cp docker/nginx.conf.example /etc/nginx/sites-available/cat.58region.ru
sudo ln -sf /etc/nginx/sites-available/cat.58region.ru /etc/nginx/sites-enabled/cat.58region.ru
sudo nginx -t && sudo systemctl reload nginx
```

Проверка HTTP до сертификата:

```bash
curl -fsS -H 'Host: cat.58region.ru' http://127.0.0.1/health
curl -fsS http://cat.58region.ru/health
```

#### 4. HTTPS

Откройте 80 и 443 (Let's Encrypt ходит на 80):

```bash
sudo ufw allow OpenSSH
sudo ufw allow 'Nginx Full'
sudo ufw enable   # если файрвол ещё не включён
```

```bash
sudo certbot --nginx -d cat.58region.ru
```

Certbot сам допишет `listen 443 ssl` и редирект с HTTP на HTTPS. Обновление сертификата — через systemd-таймер certbot, отдельно ничего ставить не нужно.

Если после certbot `https://` даёт `Connection refused` — nginx не слушает IPv4:443 (часто certbot оставляет только `[::]:443`). Замените сайт готовым SSL-конфигом:

```bash
sudo ss -tlnp | grep -E ':80|:443'
sudo cp docker/nginx-ssl.conf.example /etc/nginx/sites-available/cat.58region.ru
sudo nginx -t && sudo systemctl reload nginx
curl -fsS https://127.0.0.1/health -H 'Host: cat.58region.ru' -k
curl -fsS https://cat.58region.ru/health
```

На хостинге с ISPmanager откройте TCP 443 в файрволе панели (ufw-правила могут не попасть в iptables панели).

#### 5. Проверка

```bash
curl -fsSI https://cat.58region.ru/health
# HTTP/2 200 (или HTTP/1.1 200)
```

Сайт: `https://cat.58region.ru`. Админка: `https://cat.58region.ru/admin`.



### Переменные окружения


| Переменная                          | Описание                                         |
| ----------------------------------- | ------------------------------------------------ |
| `YOUTUBE_API_KEY`                   | Ключ YouTube Data API                            |
| `YOUTUBE_CHANNEL_ID`                | ID канала для админки                            |
| `ADMIN_USERNAME` / `ADMIN_PASSWORD` | Доступ к `/admin`                                |
| `SESSION_SECRET`                    | Секрет сессии для CSRF (обязателен в production) |
| `HOST_PORT`                         | Порт на хосте (по умолчанию `4567`)              |
| `PLAYLIST_IDS`                      | Для CLI внутри контейнера (опционально)          |


Данные (`data/`) монтируются как volume — каталоги, превью и JSON не теряются при обновлении образа.

---



## 📁 Структура данных

- **Каталоги** — `data/catalog-YYYYMMDD-HHMMSS.json`
- **Плейлисты по отдельности** — `data/playlists/{playlist_id}.json`
- **Превью** — `data/thumbnails/{video_id}.jpg`
- **Последний выбор плейлистов** — `data/.last-playlist-selection.json`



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

