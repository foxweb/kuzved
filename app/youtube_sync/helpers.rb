# frozen_string_literal: true

require 'time'

module YoutubeSync
  module Helpers
    THUMB_QUALITIES = %i[default medium high standard maxres].freeze
    THUMB_URL_QUALITIES = %w[maxres standard high medium default].freeze

    def self.dig_attr(obj, *keys)
      keys.reduce(obj) do |acc, key|
        break nil if acc.nil?

        acc[key] || acc[key.to_s] || (key.is_a?(Symbol) ? acc[key.to_s] : acc[key.to_sym])
      end
    end

    def self.best_thumb_url(thumbnails)
      return nil unless thumbnails.is_a?(Hash)

      THUMB_URL_QUALITIES.each do |quality|
        url = dig_attr(thumbnails, quality, :url)
        return url unless url.to_s.strip.empty?
      end
      nil
    end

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

    def self.duration_hms(seconds)
      return nil if seconds.nil?

      s = seconds.to_i
      h = s / 3600
      m = (s % 3600) / 60
      sec = s % 60
      if h.positive?
        format('%<h>d:%<m>02d:%<s>02d', h: h, m: m, s: sec)
      else
        format('%<m>d:%<s>02d', m: m, s: sec)
      end
    end

    def self.human_time(value)
      return nil if value.nil? || value.to_s.strip.empty?

      Time.parse(value.to_s).getlocal.strftime('%d.%m.%Y %H:%M')
    rescue ArgumentError
      value.to_s
    end
  end
end
