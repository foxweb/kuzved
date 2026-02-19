# frozen_string_literal: true

require 'fileutils'
require 'open-uri'
require 'uri'

module YoutubeSync
  class ThumbnailDownloader
    THUMBNAILS_SUBDIR = File.join('data', 'thumbnails').freeze

    def initialize(base_dir:, logger:)
      @thumbnails_dir = File.join(base_dir, THUMBNAILS_SUBDIR)
      @logger = logger
      FileUtils.mkdir_p(@thumbnails_dir)
    end

    def local_path(video_id)
      File.join(@thumbnails_dir, "#{video_id}.jpg")
    end

    # Downloads maxres thumbnail for the video unless the file already exists.
    # Returns the local path on success, nil otherwise.
    def download(video_id:, thumbnails:)
      return nil if video_id.to_s.strip.empty?

      url = maxres_url(thumbnails)
      return nil if url.nil?

      dest = local_path(video_id)
      if File.exist?(dest)
        @logger.debug("Thumbnail already cached: #{dest}")
        return dest
      end

      fetch_to_file(url, dest, video_id)
    end

    private

    def maxres_url(thumbnails)
      return nil unless thumbnails.is_a?(Hash)

      t = thumbnails[:maxres] || thumbnails['maxres']
      return nil unless t.is_a?(Hash)

      url = t[:url] || t['url']
      url.to_s.strip.empty? ? nil : url
    end

    def fetch_to_file(url, dest, video_id)
      URI.parse(url).open('rb') do |remote|
        File.binwrite(dest, remote.read)
      end
      @logger.debug("Thumbnail downloaded: #{dest}")
      dest
    rescue OpenURI::HTTPError, SocketError, Errno::ECONNRESET, RuntimeError => e
      @logger.warn("Could not download thumbnail for #{video_id}: #{e.message}")
      nil
    end
  end
end
