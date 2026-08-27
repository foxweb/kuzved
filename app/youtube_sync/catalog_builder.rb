# frozen_string_literal: true

module YoutubeSync
  class CatalogBuilder
    BASE_WATCH_URL = 'https://youtu.be/'

    def initialize(client:, logger:, thumbnail_downloader: nil)
      @client = client
      @logger = logger
      @thumbnail_downloader = thumbnail_downloader
    end

    def build(playlist_ids:, sort: true)
      items = []
      playlist_ids.each do |playlist_id|
        @logger.info("Fetching playlist items: #{playlist_id}")
        video_ids, playlist_meta = @client.fetch_playlist_video_ids(playlist_id)
        @logger.info("Fetching video details (#{video_ids.size} videos) for playlist: #{playlist_id}")
        videos_by_id = @client.fetch_videos_by_id(video_ids)

        video_ids.each do |video_id|
          meta = playlist_meta[video_id] || { playlist_id: playlist_id }
          video = videos_by_id[video_id]
          card = video ? card_from_video(video, meta) : card_from_fallback(video_id, meta)
          download_thumbnail(card)
          items << card
        end
      end

      if sort
        items.sort_by! { |x| [x[:published_at].nil? ? 1 : 0, x[:published_at].to_s] }
        items.reverse!
      end

      items
    end

    private

    def download_thumbnail(card)
      return unless @thumbnail_downloader
      return if card[:video_id].to_s.strip.empty?

      @thumbnail_downloader.download(
        video_id: card[:video_id],
        thumbnails: card[:thumbnails]
      )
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
        like_count: (video.statistics&.like_count.to_i if video.respond_to?(:statistics)),
        comment_count: (video.statistics&.comment_count.to_i if video.respond_to?(:statistics)),
        watch_url: "#{BASE_WATCH_URL}#{video.id}",
        position: meta[:position],
        added_to_playlist_at: meta[:added_to_playlist_at],
        unavailable: false
      }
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
        watch_url: "#{BASE_WATCH_URL}#{video_id}",
        position: meta[:position],
        added_to_playlist_at: meta[:added_to_playlist_at],
        unavailable: true
      }
    end
  end
end
