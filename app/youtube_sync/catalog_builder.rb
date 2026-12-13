# frozen_string_literal: true

module YoutubeSync
  class CatalogBuilder
    BASE_WATCH_URL = 'https://youtu.be/'

    ProgressUpdate = Struct.new(:stage, :message, :current, :total, :percent, keyword_init: true)

    def initialize(client:, logger:, thumbnail_downloader: nil)
      @client = client
      @logger = logger
      @thumbnail_downloader = thumbnail_downloader
    end

    def build(playlist_ids:, sort: true, on_progress: nil)
      items = []
      total_steps = estimate_total_steps(playlist_ids)
      current_step = 0

      report = lambda do |stage:, message:, increment: 1|
        current_step += increment
        percent = total_steps.positive? ? [(current_step * 100) / total_steps, 100].min : 0
        on_progress&.call(
          ProgressUpdate.new(
            stage: stage,
            message: message,
            current: current_step,
            total: total_steps,
            percent: percent
          )
        )
      end

      report.call(
        stage: 'fetching_playlists',
        message: 'Подготовка к сбору каталога…',
        increment: 0
      )

      playlist_ids.each_with_index do |playlist_id, index|
        @logger.info("Fetching playlist items: #{playlist_id}")
        report.call(
          stage: 'fetching_playlists',
          message: "Загрузка плейлиста #{index + 1}/#{playlist_ids.size}…"
        )

        video_ids, playlist_meta = @client.fetch_playlist_video_ids(playlist_id)
        total_steps += video_ids.size * 2
        @logger.info("Fetching video details (#{video_ids.size} videos) for playlist: #{playlist_id}")

        videos_by_id = @client.fetch_videos_by_id(video_ids)
        playlist_cards = []

        video_ids.each_with_index do |video_id, video_index|
          meta = playlist_meta[video_id] || { playlist_id: playlist_id }
          video = videos_by_id[video_id]
          card = video ? card_from_video(video, meta) : card_from_fallback(video_id, meta)

          report.call(
            stage: 'fetching_items',
            message: "Обработка видео #{video_index + 1}/#{video_ids.size} (плейлист #{index + 1}/#{playlist_ids.size})…"
          )

          playlist_cards << card
        end

        download_thumbnails_batch(
          playlist_cards,
          playlist_index: index,
          playlist_count: playlist_ids.size,
          report: report
        )

        items.concat(playlist_cards)
      end

      if sort
        items.sort_by! { |x| [x[:published_at].nil? ? 1 : 0, x[:published_at].to_s] }
        items.reverse!
      end

      report.call(stage: 'writing_files', message: 'Запись файлов каталога…')
      items
    end

    private

    def estimate_total_steps(playlist_ids)
      playlist_ids.size + (playlist_ids.size * 2) + 1
    end

    def download_thumbnails_batch(cards, playlist_index:, playlist_count:, report:)
      return if cards.empty?

      unless @thumbnail_downloader
        cards.each { report.call(stage: 'downloading_thumbnails', message: 'Превью пропущены') }
        return
      end

      completed = 0
      mutex = Mutex.new
      total = cards.size

      @thumbnail_downloader.download_many(cards) do |_entry|
        done = mutex.synchronize { completed += 1 }
        report.call(
          stage: 'downloading_thumbnails',
          message: "Превью #{done}/#{total} (плейлист #{playlist_index + 1}/#{playlist_count})…"
        )
      end

      cards.each do |card|
        video_id = card[:video_id].to_s
        card[:thumbnail_cached] = !video_id.strip.empty? && @thumbnail_downloader.cached?(video_id)
      end
    end

    def card_from_video(video, meta)
      published_at = Helpers.time_to_iso8601(video.snippet&.published_at)
      duration_iso = video.content_details&.duration
      {
        playlist_id: meta[:playlist_id],
        video_id: video.id,
        title: Helpers.clean_video_title(video.snippet&.title),
        published_at: published_at,
        duration: duration_iso,
        duration_seconds: Duration.iso8601_to_seconds(duration_iso),
        thumbnails: Helpers.thumbnails_hash(video.snippet&.thumbnails),
        tags: extract_tags(video),
        like_count: (video.statistics&.like_count.to_i if video.respond_to?(:statistics)),
        comment_count: (video.statistics&.comment_count.to_i if video.respond_to?(:statistics)),
        watch_url: "#{BASE_WATCH_URL}#{video.id}",
        position: meta[:position],
        added_to_playlist_at: meta[:added_to_playlist_at],
        unavailable: false
      }
    end

    def extract_tags(video)
      Array(video.snippet&.tags).map(&:to_s).map(&:strip).reject(&:empty?)
    end

    def card_from_fallback(video_id, meta)
      {
        playlist_id: meta[:playlist_id],
        video_id: video_id,
        title: Helpers.clean_video_title(meta[:fallback_title]),
        published_at: nil,
        duration: nil,
        duration_seconds: nil,
        thumbnails: meta[:fallback_thumbnails],
        tags: [],
        watch_url: "#{BASE_WATCH_URL}#{video_id}",
        position: meta[:position],
        added_to_playlist_at: meta[:added_to_playlist_at],
        unavailable: true
      }
    end
  end
end
