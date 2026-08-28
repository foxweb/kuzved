# AGENTS.md — инструкции для AI-агентов

Проект **YouTube Sync**: сбор каталога видео из плейлистов YouTube (Data API v3), JSON-каталоги, локальные превью, веб-интерфейс для просмотра и фильтрации.

## Стек и окружение

- **Язык**: Ruby
- **Веб**: Sinatra, Slim (шаблоны), Puma
- **API**: YouTube Data API v3 (`google-apis-youtube_v3`)
- **Конфиг**: dotenv — переменные из `.env.local` и `.env` (см. `.env.example`)

Не коммитить API-ключи. Секреты только в `.env.local` (в `.gitignore`).

## Структура проекта

- `app/boot.rb` — загрузка dotenv и bundler, точка входа для приложения
- `app/youtube_sync.rb` — основной модуль и автозагрузка компонентов
- `app/youtube_sync/` — логика синхронизации:
  - `client.rb` — запросы к YouTube API
  - `catalog_builder.rb` — сбор каталога из плейлистов
  - `thumbnail_downloader.rb` — скачивание превью в `data/thumbnails/`
  - `cli.rb` — CLI-команда
  - `duration.rb`, `helpers.rb` — утилиты
- `app/web/` — веб-приложение:
  - `app.rb` — маршруты Sinatra
  - `views/*.slim` — шаблоны (layout, catalog, admin, playlists)
  - `public/app.css` — стили
- `data/` — каталоги `catalog-*.json`, `playlists/*.json`, `thumbnails/*.jpg`
- `bin/youtube_sync` — CLI, `bin/server` — запуск веб-сервера
- `Dockerfile`, `docker-compose.yml` — деплой в production

## Запуск и тесты

- Установка: `bundle install`
- CLI: `./bin/youtube_sync --out data/catalog.json` (или `--playlist PLxxx`)
- Веб: `./bin/server` или `bundle exec rackup -p 4567`
- Docker: `docker compose up -d --build` (см. README)
- Дымовой тест: `./bin/smoke`

## Соглашения при правках

- Сохранять стиль кода (есть `.rubocop.yml`).
- Новую логику YouTube/каталога — в `app/youtube_sync/`, веб — в `app/web/`.
- Шаблоны — только Slim; не добавлять лишние зависимости без необходимости.
- Человекочитаемые даты и фильтр по плейлистам уже есть — при доработках UI не ломать существующее поведение каталога и фильтров.

## Полезные ссылки

- README.md — установка, использование, формат JSON-каталога.
