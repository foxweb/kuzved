# frozen_string_literal: true

require 'google/apis/youtube_v3'

module YoutubeSync
  class Client
    SKIP_PLAYLIST_ITEM_TITLES = ['Private video', 'Deleted video'].freeze

    def initialize(api_key:, open_timeout_sec:, read_timeout_sec:, retries:, logger:)
      @service = Google::Apis::YoutubeV3::YouTubeService.new
      @service.key = api_key
      # youtube.googleapis.com times out on some networks; the v3 API is also served here.
      @service.root_url = 'https://www.googleapis.com/'
      @service.client_options.open_timeout_sec = open_timeout_sec
      @service.client_options.read_timeout_sec = read_timeout_sec
      @retries = retries
      @logger = logger
    end

    def fetch_playlist_video_ids(playlist_id)
      next_page_token = nil
      video_ids = []
      playlist_item_meta = {}

      loop do
        response = with_retries do
          @service.list_playlist_items(
            'snippet,contentDetails',
            playlist_id: playlist_id,
            max_results: 50,
            page_token: next_page_token
          )
        end

        response.items.each do |item|
          title = item.snippet&.title.to_s
          next if SKIP_PLAYLIST_ITEM_TITLES.include?(title)

          video_id = item.content_details&.video_id
          next if video_id.nil? || video_id.to_s.strip.empty?

          video_ids << video_id
          playlist_item_meta[video_id] = {
            playlist_id: playlist_id,
            position: item.snippet&.position,
            added_to_playlist_at: Helpers.time_to_iso8601(item.snippet&.published_at),
            fallback_title: item.snippet&.title,
            fallback_thumbnails: Helpers.thumbnails_hash(item.snippet&.thumbnails)
          }
        end

        next_page_token = response.next_page_token
        break if next_page_token.nil?
      end

      [video_ids, playlist_item_meta]
    end

    def fetch_videos_by_id(video_ids)
      video_ids.each_slice(50).with_object({}) do |slice, acc|
        response = with_retries do
          @service.list_videos(
            'snippet,contentDetails,statistics',
            id: slice.join(','),
            max_results: 50
          )
        end
        response.items.each { |v| acc[v.id] = v }
      end
    end

    def fetch_playlists_for_channel(channel_id)
      next_page_token = nil
      playlists = []

      loop do
        response = with_retries do
          @service.list_playlists(
            'snippet,contentDetails',
            channel_id: channel_id,
            max_results: 50,
            page_token: next_page_token
          )
        end

        response.items.each do |pl|
          playlists << {
            playlist_id: pl.id,
            title: pl.snippet&.title,
            published_at: Helpers.time_to_iso8601(pl.snippet&.published_at),
            item_count: pl.content_details&.item_count,
            thumbnails: Helpers.thumbnails_hash(pl.snippet&.thumbnails)
          }
        end

        next_page_token = response.next_page_token
        break if next_page_token.nil?
      end

      playlists
    end

    def fetch_playlists_by_ids(playlist_ids)
      playlist_ids
        .map(&:to_s)
        .map(&:strip)
        .reject(&:empty?)
        .uniq
        .each_slice(50)
        .with_object([]) do |slice, acc|
          response = with_retries do
            @service.list_playlists(
              'snippet,contentDetails',
              id: slice.join(','),
              max_results: 50
            )
          end

          response.items.each do |pl|
            acc << {
              playlist_id: pl.id,
              title: pl.snippet&.title,
              published_at: Helpers.time_to_iso8601(pl.snippet&.published_at),
              item_count: pl.content_details&.item_count,
              thumbnails: Helpers.thumbnails_hash(pl.snippet&.thumbnails)
            }
          end
        end
    end

    private

    def with_retries
      attempt = 0
      begin
        attempt += 1
        yield
      rescue Google::Apis::TransmissionError, Google::Apis::ServerError => e
        raise if attempt >= @retries

        sleep_backoff(attempt, e)
        retry
      rescue Google::Apis::RateLimitError => e
        raise if attempt >= @retries

        sleep_backoff(attempt, e, base: 2.0)
        retry
      rescue Google::Apis::ClientError => e
        # Retry transient client errors (429, some 403 quota cases).
        retryable = [429, 500, 502, 503, 504].include?(e.status_code)
        retryable ||= e.status_code == 403 && e.message.to_s.downcase.include?('quota')
        raise unless retryable
        raise if attempt >= @retries

        sleep_backoff(attempt, e, base: 2.0)
        retry
      end
    end

    def sleep_backoff(attempt, error, base: 1.0)
      seconds = (base * (2**(attempt - 1))) + (rand * 0.25)
      @logger.warn("Retrying after error (attempt #{attempt}/#{@retries}) #{error.class}: #{error.message}")
      sleep(seconds)
    end
  end
end
