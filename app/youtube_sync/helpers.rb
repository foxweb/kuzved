# frozen_string_literal: true

require 'time'

module YoutubeSync
  module Helpers
    THUMB_QUALITIES = %i[default medium high standard maxres].freeze

    def self.time_to_iso8601(value)
      return nil if value.nil?

      t =
        if value.respond_to?(:to_time)
          value.to_time
        else
          Time.parse(value.to_s)
        end

      t.utc.iso8601
    rescue ArgumentError
      nil
    end

    def self.thumbnails_hash(thumbnails)
      return nil if thumbnails.nil?

      THUMB_QUALITIES.each_with_object({}) do |q, acc|
        next unless thumbnails.respond_to?(q)

        thumb = thumbnails.public_send(q)
        next if thumb.nil? || thumb.url.to_s.strip.empty?

        acc[q] = { url: thumb.url, width: thumb.width, height: thumb.height }
      end
    end

    # Убирает [4K] и подобные метки из заголовка видео
    def self.clean_video_title(title)
      return nil if title.nil?

      title.to_s.gsub(/\s*\[4K\]\s*/i, ' ').strip.gsub(/\s+/, ' ')
    end
  end
end
