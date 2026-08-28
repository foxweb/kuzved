# frozen_string_literal: true

require 'fileutils'
require 'open-uri'
require 'uri'

module YoutubeSync
  class ThumbnailDownloader
    THUMBNAILS_SUBDIR = File.join('data', 'thumbnails').freeze
    ALLOWED_HOSTS = %w[i.ytimg.com i9.ytimg.com yt3.ggpht.com yt3.googleusercontent.com].freeze
    MAX_BYTES = 5 * 1024 * 1024

    def initialize(base_dir:, logger:)
      @thumbnails_dir = File.join(base_dir, THUMBNAILS_SUBDIR)
      @logger = logger
      FileUtils.mkdir_p(@thumbnails_dir)
    end

    def local_path(video_id)
      File.join(@thumbnails_dir, "#{video_id}.jpg")
    end

    def cached?(video_id)
      File.exist?(local_path(video_id))
    end

    # Downloads maxres thumbnail for the video unless the file already exists.
    # Returns the local path on success, nil otherwise.
    def download(video_id:, thumbnails:)
      return local_path(video_id) if cached?(video_id)
      return nil if video_id.to_s.strip.empty?

      url = maxres_url(thumbnails)
      return nil if url.nil?

      dest = local_path(video_id)
      fetch_to_file(url, dest, video_id)
    end

    private

    def maxres_url(thumbnails)
      Helpers.best_thumb_url(thumbnails)
    end

    def fetch_to_file(url, dest, video_id)
      uri = URI.parse(url)
      unless uri.is_a?(URI::HTTP) && uri.scheme == 'https' && ALLOWED_HOSTS.include?(uri.host)
        @logger.warn("Blocked thumbnail URL for #{video_id}: #{uri.host || url}")
        return nil
      end

      size = 0
      uri.open('rb') do |remote|
        File.open(dest, 'wb') do |file|
          while (chunk = remote.read(16 * 1024))
            size += chunk.bytesize
            raise "Thumbnail exceeds #{MAX_BYTES} bytes" if size > MAX_BYTES

            file.write(chunk)
          end
        end
      end
      @logger.debug("Thumbnail downloaded: #{dest}")
      dest
    rescue OpenURI::HTTPError, SocketError, Errno::ECONNRESET, RuntimeError => e
      FileUtils.rm_f(dest)
      @logger.warn("Could not download thumbnail for #{video_id}: #{e.message}")
      nil
    end
  end
end
