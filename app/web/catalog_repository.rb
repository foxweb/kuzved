# frozen_string_literal: true

require 'json'
require 'fileutils'

module YoutubeSync
  module Web
    class CatalogRepository
      CATALOG_FILENAME_RE = /\Acatalog-(\d{8})-(\d{6})\.json\z/

      class << self
        attr_accessor :cache

        def invalidate_cache!
          @cache = nil
        end
      end

      def initialize(data_dir:, production: false)
        @data_dir = data_dir
        @production = production
      end

      def latest_catalog_path
        files = Dir.glob(File.join(@data_dir, 'catalog-*.json'))
        files.max_by { |f| catalog_timestamp_from_path(f) || Time.at(0) }
      end

      def latest_generated_at
        load&.dig(:generated_at)
      end

      def load
        path = latest_catalog_path
        return nil unless path

        mtime = File.mtime(path)
        cached = self.class.cache
        return cached[:data] if cached && cached[:path] == path && cached[:mtime] == mtime

        data = parse_json_file(path)
        base_view = build_base_view(data)
        self.class.cache = { path: path, mtime: mtime, data: data, base_view: base_view }
        data
      end

      def prepare_view(playlist_filter:)
        path = latest_catalog_path
        return nil unless path

        mtime = File.mtime(path)
        cached = self.class.cache
        load unless cached && cached[:path] == path && cached[:mtime] == mtime && cached[:base_view]
        cached = self.class.cache

        base = cached[:base_view]
        return nil unless base

        filter = normalize_playlist_filter(playlist_filter)
        return { invalid_playlist_filter: true } if !filter.empty? && !base[:known_ids].include?(filter)

        items =
          if filter.empty?
            base[:deduped_items]
          else
            base[:raw_items].select { |x| item_playlist_id(x) == filter }
          end

        {
          generated_at: base[:generated_at],
          playlists: base[:playlists],
          playlists_meta: base[:playlists_meta],
          items: items,
          all_items_count: base[:all_items_count],
          playlist_options: base[:playlist_options],
          playlist_filter: filter
        }
      end

      def self.atomic_write_json(path, data)
        dir = File.dirname(path)
        FileUtils.mkdir_p(dir)
        temp = File.join(dir, ".#{File.basename(path)}.#{Process.pid}.tmp")
        File.write(temp, JSON.pretty_generate(data))
        File.rename(temp, path)
      end

      private

      def build_base_view(data)
        generated_at = data[:generated_at]
        playlists = data[:playlists] || []
        playlists_meta = data[:playlists_meta] || []
        raw_items = filter_private_items(data[:items] || [])

        all_items_count = raw_items.map { |x| item_video_id(x) }.reject(&:empty?).uniq.size

        meta_by_id = build_meta_by_id(playlists_meta)
        playlist_ids_from_items = extract_playlist_ids_from_items(raw_items)
        ids = (playlists + playlist_ids_from_items).map(&:to_s).map(&:strip).reject(&:empty?).uniq

        counts_by_playlist = raw_items.each_with_object(Hash.new(0)) do |x, acc|
          pid = item_playlist_id(x)
          acc[pid] += 1 unless pid.empty?
        end

        playlist_options = ids.map do |pid|
          title = meta_by_id.dig(pid, :title)
          title = pid if title.nil? || title.empty?
          { id: pid, title: title, count: counts_by_playlist[pid] }
        end
        playlist_options.sort_by! { |x| [-x[:count].to_i, x[:title].to_s.downcase] }

        {
          generated_at: generated_at,
          playlists: playlists,
          playlists_meta: playlists_meta,
          raw_items: raw_items,
          deduped_items: dedupe_items_by_video_id(raw_items),
          all_items_count: all_items_count,
          playlist_options: playlist_options,
          known_ids: playlist_options.map { |x| x[:id] }
        }
      end

      def normalize_playlist_filter(value)
        filter = value.to_s.strip
        filter == 'all' ? '' : filter
      end

      def filter_private_items(items)
        items.reject do |x|
          title = YoutubeSync::Helpers.dig_attr(x, :title).to_s
          title.casecmp('Private video').zero?
        end
      end

      def catalog_timestamp_from_path(path)
        basename = File.basename(path)
        match = basename.match(CATALOG_FILENAME_RE)
        return nil unless match

        Time.strptime("#{match[1]}#{match[2]}", '%Y%m%d%H%M%S')
      rescue ArgumentError
        nil
      end

      def parse_json_file(path)
        JSON.parse(File.read(path), symbolize_names: true)
      rescue Errno::ENOENT
        raise CatalogNotFoundError, json_error_message('JSON file not found', path)
      rescue JSON::ParserError => e
        raise CatalogParseError, "Invalid JSON: #{e.message}"
      end

      def json_error_message(prefix, path)
        return prefix if @production

        "#{prefix}: #{path}"
      end

      def build_meta_by_id(playlists_meta)
        return {} unless playlists_meta.is_a?(Array)

        playlists_meta.each_with_object({}) do |m, acc|
          next unless m.is_a?(Hash)

          pid = (YoutubeSync::Helpers.dig_attr(m, :playlist_id) ||
                 YoutubeSync::Helpers.dig_attr(m, :id)).to_s.strip
          next if pid.empty?

          acc[pid] = {
            id: pid,
            title: YoutubeSync::Helpers.dig_attr(m, :title).to_s.strip,
            file: YoutubeSync::Helpers.dig_attr(m, :file).to_s.strip
          }
        end
      end

      def extract_playlist_ids_from_items(items)
        items
          .map { |x| item_playlist_id(x) }
          .reject(&:empty?)
          .uniq
      end

      def item_video_id(item)
        return '' unless item.is_a?(Hash)

        YoutubeSync::Helpers.dig_attr(item, :video_id).to_s.strip
      end

      def item_playlist_id(item)
        return '' unless item.is_a?(Hash)

        YoutubeSync::Helpers.dig_attr(item, :playlist_id).to_s.strip
      end

      def dedupe_items_by_video_id(items)
        seen_video_ids = {}
        items.each_with_object([]) do |item, acc|
          video_id = item_video_id(item)
          next if video_id.empty? || seen_video_ids[video_id]

          seen_video_ids[video_id] = true
          acc << item
        end
      end

      class CatalogNotFoundError < StandardError; end
      class CatalogParseError < StandardError; end
    end
  end
end
