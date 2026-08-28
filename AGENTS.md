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
  - `catalog_build_runner.rb` — фоновый сбор каталога (lock-файл)
  - `thumbnail_downloader.rb` — скачивание превью в `data/thumbnails/`
  - `cli.rb` — CLI-команда
  - `duration.rb`, `helpers.rb` — утилиты
- `app/web/` — веб-приложение:
  - `app.rb` — маршруты Sinatra
  - `catalog_repository.rb` — загрузка/кэш каталога, подготовка данных для UI
  - `views/*.slim` — шаблоны (layout, catalog, admin, playlists)
  - `public/app.css` — стили
  - `public/admin-build-status.js` — polling статуса сборки каталога в админке
- `test/` — Minitest (CatalogRepository, CatalogBuildRunner, health)
- `data/` — каталоги `catalog-*.json`, `playlists/*.json`, `thumbnails/*.jpg`, `.catalog-build.status.json`
- `bin/youtube_sync` — CLI, `bin/server` — запуск веб-сервера
- `Dockerfile`, `docker-compose.yml` — деплой в production

## Запуск и тесты

- Установка: `bundle install`
- CLI: `./bin/youtube_sync --out data/catalog.json` (или `--playlist PLxxx`)
- Веб: `./bin/server` или `bundle exec rackup -p 4567`
- Docker: `docker compose up -d --build` (см. README)
- Тесты: `./bin/test`
- Дымовой тест: `./bin/smoke`
- Линтер: `bundle exec rubocop`

## Соглашения при правках

- Сохранять стиль кода (есть `.rubocop.yml`).
- **RuboCop обязателен:** перед завершением задачи и перед каждым коммитом запускать `bundle exec rubocop` по изменённым файлам (или по всему проекту). Коммитить только если RuboCop проходит без offenses; найденные замечания исправлять, а не отключать cop без необходимости.
- Новую логику YouTube/каталога — в `app/youtube_sync/`, веб — в `app/web/`.
- Шаблоны — только Slim; не добавлять лишние зависимости без необходимости.
- Человекочитаемые даты и фильтр по плейлистам уже есть — при доработках UI не ломать существующее поведение каталога и фильтров.

## Полезные ссылки

- README.md — установка, использование, формат JSON-каталога.
