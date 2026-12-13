# frozen_string_literal: true

require 'json'
require 'fileutils'

module YoutubeSync
  class ThumbnailPruner
    def initialize(project_root:, data_dir:, logger:)
      @project_root = project_root
      @data_dir = data_dir
      @thumbnails_dir = File.join(data_dir, 'thumbnails')
      @logger = logger
    end

    def orphan_paths
      known = catalog_video_ids
      Dir.glob(File.join(@thumbnails_dir, '*.jpg')).reject do |path|
        vid = File.basename(path, '.jpg')
        known.include?(vid)
      end.sort
    end

    # Returns { orphans: [...], deleted: [...], dry_run: bool }
    def prune!(delete: false)
      orphans = orphan_paths
      deleted = []

      if delete
        orphans.each do |path|
          FileUtils.rm_f(path)
          deleted << path
          @logger.info("Removed orphan thumbnail: #{path}")
        end
      else
        orphans.each { |path| @logger.info("Orphan thumbnail: #{path}") }
      end

      { orphans: orphans, deleted: deleted, dry_run: !delete }
    end

    private

    def catalog_video_ids
      path = latest_catalog_path
      return Set.new unless path

      data = JSON.parse(File.read(path))
      ids = Array(data['items']).filter_map do |item|
        id = item['video_id'] || item[:video_id]
        id.to_s.strip.empty? ? nil : id.to_s
      end
      Set.new(ids)
    rescue JSON::ParserError, Errno::ENOENT
      Set.new
    end

    def latest_catalog_path
      files = Dir.glob(File.join(@data_dir, 'catalog-*.json'))
      files.max_by { |f| catalog_timestamp_from_path(f) || Time.at(0) }
    end

    def catalog_timestamp_from_path(path)
      basename = File.basename(path)
      match = basename.match(/\Acatalog-(\d{8})-(\d{6})\.json\z/)
      return nil unless match

      Time.strptime("#{match[1]}#{match[2]}", '%Y%m%d%H%M%S')
    rescue ArgumentError
      nil
    end
  end
end
