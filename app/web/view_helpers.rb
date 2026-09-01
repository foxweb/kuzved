# frozen_string_literal: true

module YoutubeSync
  module Web
    module ViewHelpers
      def catalog_url(playlist_id: nil, search_query: nil)
        query = {}
        pid = playlist_id.to_s.strip
        query[:playlist_id] = pid unless pid.empty? || pid == 'all'

        search = search_query.to_s.strip
        query[:q] = search unless search.empty?

        return '/' if query.empty?

        "/?#{Rack::Utils.build_query(query)}"
      end

      def normalize_catalog_query(query)
        qs = query.except('file')
        pid = qs['playlist_id'].to_s.strip
        qs = qs.except('playlist_id') if pid.empty? || pid == 'all'
        qs
      end

      def duration_hms(seconds)
        YoutubeSync::Helpers.duration_hms(seconds)
      end

      def human_time(value)
        YoutubeSync::Helpers.human_time(value)
      end

      def best_thumb(thumbnails)
        YoutubeSync::Helpers.best_thumb_url(thumbnails)
      end

      def display_title(item)
        raw = YoutubeSync::Helpers.dig_attr(item, :title)
        cleaned = YoutubeSync::Helpers.clean_video_title(raw)
        cleaned && !cleaned.empty? ? cleaned : YoutubeSync::Helpers.dig_attr(item, :video_id)
      end

      def search_tags_text(item)
        tags = YoutubeSync::Helpers.dig_attr(item, :tags)
        return '' unless tags.is_a?(Array)

        tags
          .map(&:to_s)
          .map(&:strip)
          .reject(&:empty?)
          .join(' ')
          .downcase
      end

      def thumbnails_dir
        File.join(project_root, 'data', 'thumbnails')
      end

      def local_thumbnail_url(video_id, item: nil)
        vid = video_id.to_s.gsub(/[^0-9A-Za-z_-]/, '')
        return nil if vid.empty?

        if item.is_a?(Hash)
          cached = YoutubeSync::Helpers.dig_attr(item, :thumbnail_cached)
          return "/thumbnails/#{vid}.jpg" if cached == true
        end

        File.exist?(File.join(thumbnails_dir, "#{vid}.jpg")) ? "/thumbnails/#{vid}.jpg" : nil
      end

      def thumb_src(item)
        local_thumbnail_url(YoutubeSync::Helpers.dig_attr(item, :video_id), item: item) ||
          best_thumb(YoutubeSync::Helpers.dig_attr(item, :thumbnails))
      end

      def render_social_links
        slim :social_links, layout: false
      end
    end
  end
end
