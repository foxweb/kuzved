# frozen_string_literal: true

require 'json'
require 'fileutils'
require 'securerandom'

module YoutubeSync
  class CatalogBuildRunner # rubocop:disable Metrics/ClassLength
    LOCK_BASENAME = '.catalog-build.lock'
    STATUS_BASENAME = '.catalog-build.status.json'
    CATALOG_RETENTION = 10
    STUCK_BUILD_SECONDS = 3600

    def initialize(project_root:, data_dir:, logger:, thumbnail_downloader: nil, spawn_fn: nil)
      @project_root = project_root
      @data_dir = data_dir
      @logger = logger
      @thumbnail_downloader = thumbnail_downloader
      @spawn_fn = spawn_fn || method(:default_spawn)
      @status_mutex = Mutex.new
    end

    def lock_path
      File.join(@data_dir, LOCK_BASENAME)
    end

    def status_path
      File.join(@data_dir, STATUS_BASENAME)
    end

    def read_status
      return idle_status unless File.exist?(status_path)

      data = JSON.parse(File.read(status_path), symbolize_names: true)
      normalize_status(data)
    rescue JSON::ParserError
      idle_status
    end

    def public_status
      status = read_status
      {
        status: status[:status],
        building: status[:status] == 'building',
        started_at: status[:started_at],
        finished_at: status[:finished_at],
        error: status[:status] == 'error' ? status[:error] : nil,
        catalog_path: status[:status] == 'success' ? status[:catalog_path] : nil,
        progress: status[:progress]
      }
    end

    def building?
      status = read_status
      return false unless status[:status] == 'building'

      return true if lock_held_by_live_process?

      cleanup_stale_build!(status)
      false
    end

    def stuck?
      status = read_status
      return false unless status[:status] == 'building'

      started = parse_time(status[:started_at])
      return false unless started

      (Time.now.utc - started) > STUCK_BUILD_SECONDS
    end

    def lock_meta
      return nil unless File.exist?(lock_path)

      read_lock_meta
    end

    # Starts a catalog build in a separate OS process via Process.spawn.
    # Returns true when the worker was started, false if another build holds the lock.
    def start_build(playlist_ids:, api_key:)
      FileUtils.mkdir_p(@data_dir)

      lock_file = File.open(lock_path, File::CREAT | File::RDWR) # rubocop:disable Style/FileOpen
      unless lock_file.flock(File::LOCK_EX | File::LOCK_NB)
        lock_file.close
        return false
      end

      started_at = Time.now.utc.iso8601
      write_status(
        status: 'building',
        started_at: started_at,
        finished_at: nil,
        error: nil,
        catalog_path: nil,
        progress: {
          current: 0,
          total: 1,
          percent: 0,
          stage: 'starting',
          message: 'Запуск сборки каталога…'
        }
      )

      pid = spawn_build_process(playlist_ids: playlist_ids, api_key: api_key, started_at: started_at)
      write_lock_file(lock_file, { started_at: started_at, pid: pid, playlist_ids: playlist_ids })
      lock_file.close
      Process.detach(pid) if pid
      true
    rescue NotImplementedError, Errno::ENOENT => e
      @logger.warn("Process.spawn unavailable (#{e.class}); falling back to in-process thread")
      lock_file&.close
      FileUtils.rm_f(lock_path)
      spawn_build_thread(playlist_ids: playlist_ids, api_key: api_key)
    end

    # Runs the catalog build in the current process (used by CLI worker).
    def execute_build(playlist_ids:, api_key:, started_at: nil)
      started_at ||= Time.now.utc.iso8601
      lock_file = nil

      begin
        lock_file = File.open(lock_path, File::CREAT | File::RDWR) # rubocop:disable Style/FileOpen
        lock_file.flock(File::LOCK_EX)
        write_lock_file(lock_file, { started_at: started_at, pid: Process.pid, playlist_ids: playlist_ids })

        run_build(playlist_ids: playlist_ids, api_key: api_key, started_at: started_at)
        maybe_spawn_prune!
      rescue StandardError => e
        @logger.error("Catalog build failed: #{e.class}: #{e.message}")
        @logger.error(e.backtrace&.first(10)&.join("\n"))
        write_status(
          status: 'error',
          started_at: started_at,
          finished_at: Time.now.utc.iso8601,
          error: e.message,
          catalog_path: nil,
          progress: read_status[:progress]
        )
        raise
      ensure
        lock_file&.close
        FileUtils.rm_f(lock_path)
        invalidate_catalog_cache!
      end
    end

    private

    def idle_status
      {
        status: 'idle',
        started_at: nil,
        finished_at: nil,
        error: nil,
        catalog_path: nil,
        progress: nil
      }
    end

    def normalize_status(data)
      idle_status.merge(data)
    end

    def write_status(payload)
      @status_mutex.synchronize { atomic_write_json(status_path, payload) }
    end

    def write_lock_file(lock_file, meta)
      lock_file.seek(0)
      lock_file.truncate(0)
      lock_file.write(JSON.generate(meta))
      lock_file.flush
    end

    def read_lock_meta
      JSON.parse(File.read(lock_path))
    rescue JSON::ParserError, Errno::ENOENT
      {}
    end

    def lock_held_by_live_process?
      return false unless File.exist?(lock_path)

      meta = read_lock_meta
      pid = meta['pid'] || meta[:pid]
      pid && process_alive?(pid.to_i)
    end

    def process_alive?(pid)
      Process.kill(0, pid)
      true
    rescue Errno::ESRCH, Errno::EPERM
      false
    end

    def cleanup_stale_build!(status)
      write_status(
        status.merge(
          status: 'error',
          finished_at: Time.now.utc.iso8601,
          error: 'Сборка каталога прервана или зависла'
        )
      )
      FileUtils.rm_f(lock_path)
    end

    def parse_time(value)
      return nil if value.nil? || value.to_s.strip.empty?

      Time.parse(value.to_s).utc
    rescue ArgumentError
      nil
    end

    def spawn_build_process(playlist_ids:, api_key:, started_at:)
      cli = File.join(@project_root, 'bin', 'youtube_sync')
      env = {
        'YOUTUBE_API_KEY' => api_key.to_s,
        'YOUTUBE_SYNC_BUILD_STARTED_AT' => started_at,
        'YOUTUBE_SYNC_DATA_DIR' => @data_dir,
        'YOUTUBE_SYNC_PROJECT_ROOT' => @project_root
      }
      cmd = [
        Gem.ruby,
        cli,
        '--build-catalog',
        '--playlists', playlist_ids.join(',')
      ]
      @spawn_fn.call(env, *cmd, chdir: @project_root, unsetenv_others: false)
    end

    def default_spawn(env, *cmd, **)
      Process.spawn(env, *cmd, **)
    end

    def spawn_build_thread(playlist_ids:, api_key:) # rubocop:disable Naming/PredicateMethod
      return false if building?

      started_at = Time.now.utc.iso8601
      File.write(
        lock_path,
        JSON.generate(started_at: started_at, pid: Process.pid, playlist_ids: playlist_ids)
      )
      write_status(
        status: 'building',
        started_at: started_at,
        finished_at: nil,
        error: nil,
        catalog_path: nil,
        progress: {
          current: 0,
          total: 1,
          percent: 0,
          stage: 'starting',
          message: 'Запуск сборки каталога…'
        }
      )

      Thread.new do
        run_build(playlist_ids: playlist_ids, api_key: api_key, started_at: started_at)
        maybe_spawn_prune!
      rescue StandardError => e
        @logger.error("Catalog build failed: #{e.class}: #{e.message}")
        write_status(
          status: 'error',
          started_at: started_at,
          finished_at: Time.now.utc.iso8601,
          error: e.message,
          catalog_path: nil,
          progress: read_status[:progress]
        )
      ensure
        FileUtils.rm_f(lock_path)
        invalidate_catalog_cache!
      end

      true
    end

    def run_build(playlist_ids:, api_key:, started_at:)
      client = Client.new(
        api_key: api_key,
        open_timeout_sec: 10,
        read_timeout_sec: 30,
        retries: 5,
        logger: @logger
      )
      downloader = @thumbnail_downloader || ThumbnailDownloader.new(base_dir: @project_root, logger: @logger)
      builder = CatalogBuilder.new(
        client: client,
        logger: @logger,
        thumbnail_downloader: downloader
      )

      on_progress = lambda do |update|
        write_status(
          status: 'building',
          started_at: started_at,
          finished_at: nil,
          error: nil,
          catalog_path: nil,
          progress: {
            current: update.current,
            total: update.total,
            percent: update.percent,
            stage: update.stage,
            message: update.message
          }
        )
      end

      playlist_meta =
        client
        .fetch_playlists_by_ids(playlist_ids)
        .each_with_object({}) do |pl, acc|
          pid = pl[:playlist_id].to_s
          acc[pid] = pl
        end

      playlist_cache_dir = File.join(@data_dir, 'playlists')
      FileUtils.mkdir_p(playlist_cache_dir)

      items = builder.build(playlist_ids: playlist_ids, sort: true, on_progress: on_progress)
      items_by_playlist = items.group_by { |item| item[:playlist_id].to_s }

      playlists_meta = playlist_ids.map do |pid|
        safe_pid = sanitize_playlist_id(pid)
        file_rel = "data/playlists/#{safe_pid}.json"
        title = playlist_meta.dig(pid, :title).to_s
        pl_items = sort_items(items_by_playlist[pid] || [])

        one_output = {
          generated_at: Time.now.utc.iso8601,
          playlists: [pid],
          playlists_meta: [{ id: pid, title: title }],
          items: pl_items
        }
        write_json(File.join(@project_root, file_rel), one_output)

        { id: pid, title: title, file: file_rel }
      end

      generated_at = Time.now.utc.iso8601
      output = {
        generated_at: generated_at,
        playlists: playlist_ids,
        playlists_meta: playlists_meta,
        items: items
      }

      fname = "data/catalog-#{Time.now.utc.strftime('%Y%m%d-%H%M%S')}.json"
      catalog_path = File.join(@project_root, fname)
      write_json(catalog_path, output)
      rotate_catalog_files!
      @logger.info("Catalog build complete: #{fname}")

      write_status(
        status: 'success',
        started_at: started_at,
        finished_at: Time.now.utc.iso8601,
        error: nil,
        catalog_path: fname,
        progress: {
          current: read_status.dig(:progress, :total) || 1,
          total: read_status.dig(:progress, :total) || 1,
          percent: 100,
          stage: 'done',
          message: 'Каталог успешно собран'
        }
      )
    end

    def maybe_spawn_prune!
      return if ENV['YOUTUBE_SYNC_SKIP_PRUNE'] == '1'

      cli = File.join(@project_root, 'bin', 'youtube_sync')
      env = {
        'YOUTUBE_SYNC_DATA_DIR' => @data_dir,
        'YOUTUBE_SYNC_PROJECT_ROOT' => @project_root
      }
      pid = @spawn_fn.call(
        env,
        Gem.ruby,
        cli,
        '--prune-thumbnails',
        '--delete',
        chdir: @project_root,
        unsetenv_others: false
      )
      Process.detach(pid) if pid
      @logger.info('Spawned orphan thumbnail prune')
    rescue StandardError => e
      @logger.warn("Could not spawn thumbnail prune: #{e.message}")
    end

    def rotate_catalog_files!
      files = Dir.glob(File.join(@data_dir, 'catalog-*.json'))
      return if files.size <= CATALOG_RETENTION

      sorted = files.sort_by { |f| catalog_timestamp_from_path(f) || Time.at(0) }
      sorted[0...(sorted.size - CATALOG_RETENTION)].each do |path|
        FileUtils.rm_f(path)
        @logger.info("Removed old catalog: #{path}")
      end
    end

    def catalog_timestamp_from_path(path)
      basename = File.basename(path)
      match = basename.match(/\Acatalog-(\d{8})-(\d{6})\.json\z/)
      return nil unless match

      Time.strptime("#{match[1]}#{match[2]}", '%Y%m%d%H%M%S')
    rescue ArgumentError
      nil
    end

    def write_json(path, data)
      if defined?(YoutubeSync::Web::CatalogRepository)
        YoutubeSync::Web::CatalogRepository.atomic_write_json(path, data)
      else
        atomic_write_json(path, data)
      end
    end

    def atomic_write_json(path, data)
      dir = File.dirname(path)
      FileUtils.mkdir_p(dir)
      # Strip leading dots so hidden targets (e.g. .catalog-build.status.json) do not
      # become "..name.pid.tmp", which collides across threads and can break rename.
      stem = File.basename(path).sub(/\A\.+/, '')
      temp = File.join(dir, ".#{stem}.#{Process.pid}.#{SecureRandom.hex(4)}.tmp")
      File.write(temp, JSON.pretty_generate(data))
      File.rename(temp, path)
    end

    def sort_items(items)
      items.sort_by { |x| [x[:published_at].nil? ? 1 : 0, x[:published_at].to_s] }.reverse
    end

    def sanitize_playlist_id(value)
      value.to_s.gsub(/[^0-9A-Za-z_-]/, '')
    end

    def invalidate_catalog_cache!
      return unless defined?(YoutubeSync::Web::CatalogRepository)

      YoutubeSync::Web::CatalogRepository.invalidate_cache!
    end
  end
end
