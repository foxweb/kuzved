## youtube-sync

Fetch videos from one or more YouTube playlists and output a **JSON catalog** suitable for rendering “cards” (thumbnail, title, published date, duration, watch link).

### Security (important)

The YouTube Data API key **must not** be committed to the repository. If you previously had a key inside `youtube_sync.rb`, consider it exposed and **revoke/rotate it** in Google Cloud Console.

### Setup

Install gems:

```bash
bundle install
```

Provide your API key and playlists via environment variables:

```bash
export YOUTUBE_API_KEY="your_api_key"
export PLAYLIST_IDS="PLxxxx,PLyyyy"
```

Or create a local file `.env.local` (recommended) and the script will load it automatically:

```bash
YOUTUBE_API_KEY="your_api_key"
PLAYLIST_IDS="PLxxxx,PLyyyy"
YOUTUBE_CHANNEL_ID="UCxxxxxxxxxxxxxxxxxxxxxx"
```

Or pass playlists via CLI options.

### Usage

CLI живёт в `bin/youtube_sync`. Записать каталог в файл:

```bash
./bin/youtube_sync --out catalog.json
# или
bundle exec ruby bin/youtube_sync --out catalog.json
```

Несколько плейлистов:

```bash
./bin/youtube_sync --playlist PLxxxx --playlist PLyyyy --out catalog.json
```

Справка по опциям (с эмодзи):

```bash
./bin/youtube_sync --help
```

Работает и старый вызов: `bundle exec ruby youtube_sync.rb --out catalog.json`

### Web UI (Sinatra + Slim)

Start the web app:

```bash
bundle exec rackup -p 4567
```

Then open:

- `/` home page
- `/catalog` renders cards from `catalog.json`
- `/channel/playlists` shows playlists from `YOUTUBE_CHANNEL_ID` and lets you build a catalog from selected playlists

### Output format

Top-level JSON object:

- `generated_at`: ISO8601 timestamp
- `playlists`: list of playlist IDs requested
- `items`: array of video “cards”

Each item contains:

- `playlist_id`
- `video_id`
- `title`
- `published_at` (ISO8601, based on `videos.snippet.publishedAt`)
- `duration` (ISO8601, `videos.contentDetails.duration`, e.g. `PT12M3S`)
- `duration_seconds` (integer)
- `thumbnails` (hash of available qualities: `default`, `medium`, `high`, `standard`, `maxres`)
- `watch_url` (short URL, `https://youtu.be/<video_id>`)
- `position` (playlist position when available)
- `added_to_playlist_at` (ISO8601 timestamp; this is *when it was added to the playlist*, not the video publish date)
- `unavailable` (true when `videos.list` could not return details, e.g. deleted/private videos)

