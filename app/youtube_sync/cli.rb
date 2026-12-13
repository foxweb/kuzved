# frozen_string_literal: true

require 'json'
require 'logger'
require 'optparse'

module YoutubeSync
  class CLI
    # rubocop:disable-next Metrics/MethodLength
    def self.run(argv)
      options = {
        api_key: ENV.fetch('YOUTUBE_API_KEY', nil),
        playlist_ids: [],
        out: nil,
        pretty: true,
        sort: true,
        debug: false,
        retries: 5,
        open_timeout_sec: 10,
        read_timeout_sec: 30,
        build_catalog: false,
        prune_thumbnails: false,
        prune_delete: false
      }

      env_playlists = ENV.fetch('PLAYLIST_IDS', nil) || ENV.fetch('YOUTUBE_PLAYLIST_IDS', nil)
      options[:playlist_ids] += env_playlists.to_s.split(',').map(&:strip).reject(&:empty?) if env_playlists

      parser = OptionParser.new do |opts|
        opts.banner = <<~BANNER
          \e[1m📺 YouTube Sync\e[0m — каталог видео из плейлистов

          \e[36mИспользование:\e[0m
            bin/youtube_sync [опции]
            bundle exec ruby bin/youtube_sync [опции]

          \e[36mПример:\e[0m
            bin/youtube_sync --out catalog.json
            PLAYLIST_IDS=PLxxx,PLyyy bin/youtube_sync --out catalog.json
            bin/youtube_sync --prune-thumbnails
            bin/youtube_sync --prune-thumbnails --delete

        BANNER

        opts.on('--key KEY', "\e[33m🔑\e[0m API ключ (или YOUTUBE_API_KEY)") { |v| options[:api_key] = v }
        opts.on('--playlist ID', "\e[33m📋\e[0m ID плейлиста (можно указать несколько раз)") { |v| options[:playlist_ids] << v }
        opts.on('--playlists CSV', "\e[33m📋\e[0m ID плейлистов через запятую") do |v|
          options[:playlist_ids] += v.to_s.split(',').map(&:strip).reject(&:empty?)
        end
        opts.on('--out PATH', "\e[33m📁\e[0m Записать JSON в файл (по умолчанию — в stdout)") { |v| options[:out] = v }
        opts.on('--[no-]pretty', "\e[33m✨\e[0m Красивый JSON (по умолчанию: да)") { |v| options[:pretty] = v }
        opts.on('--[no-]sort', "\e[33m📅\e[0m Сортировка по дате публикации (по умолчанию: да)") { |v| options[:sort] = v }
        opts.on('--retries N', Integer, "\e[33m🔄\e[0m Число повторов при ошибке (по умолчанию: 5)") { |v| options[:retries] = v }
        opts.on('--open-timeout N', Integer,
                "\e[33m⏱\e[0m Таймаут соединения, сек (по умолчанию: 10)") { |v| options[:open_timeout_sec] = v }
        opts.on('--read-timeout N', Integer,
                "\e[33m⏱\e[0m Таймаут чтения, сек (по умолчанию: 30)") { |v| options[:read_timeout_sec] = v }
        opts.on('--build-catalog', "\e[33m🏗\e[0m Фоновая сборка каталога (вызывается веб-админкой)") do
          options[:build_catalog] = true
        end
        opts.on('--prune-thumbnails', "\e[33m🧹\e[0m Найти превью без видео в последнем каталоге") do
          options[:prune_thumbnails] = true
        end
        opts.on('--delete', "\e[33m🗑\e[0m Удалить найденные orphan-превью (с --prune-thumbnails)") do
          options[:prune_delete] = true
        end
        opts.on('--debug', "\e[33m🐛\e[0m Режим отладки") { options[:debug] = true }
        opts.on('-h', '--help', "\e[33m❓\e[0m Показать эту справку") do
          puts opts
          return 0
        end
      end

      parser.parse!(argv)

      options[:playlist_ids] = options[:playlist_ids].map(&:strip).reject(&:empty?).uniq

      logger = Logger.new($stderr)
      logger.level = options[:debug] ? Logger::DEBUG : Logger::INFO
      if options[:debug]
        begin
          require 'awesome_pry'
        rescue LoadError
          logger.debug('awesome_pry not available; continuing without it')
        end
      end

      return run_prune(options, logger) if options[:prune_thumbnails]
      return run_build_catalog(options, logger) if options[:build_catalog]

      if options[:api_key].to_s.strip.empty?
        warn('Missing API key. Set YOUTUBE_API_KEY or pass --key.')
        warn(parser)
        return 1
      end
      if options[:playlist_ids].empty?
        warn('Missing playlist IDs. Set PLAYLIST_IDS or pass --playlist/--playlists.')
        warn(parser)
        return 1
      end

      client = Client.new(
        api_key: options[:api_key],
        open_timeout_sec: options[:open_timeout_sec],
        read_timeout_sec: options[:read_timeout_sec],
        retries: options[:retries],
        logger: logger
      )
      builder = CatalogBuilder.new(client: client, logger: logger)
      items = builder.build(playlist_ids: options[:playlist_ids], sort: options[:sort])

      output = {
        generated_at: Time.now.utc.iso8601,
        playlists: options[:playlist_ids],
        items: items
      }

      json = options[:pretty] ? JSON.pretty_generate(output) : JSON.generate(output)

      if options[:out]
        File.write(options[:out], json)
      else
        puts(json)
      end

      0
    end

    def self.run_build_catalog(options, logger)
      if options[:api_key].to_s.strip.empty?
        warn('Missing API key for --build-catalog.')
        return 1
      end
      if options[:playlist_ids].empty?
        warn('Missing playlist IDs for --build-catalog.')
        return 1
      end

      project_root = ENV.fetch('YOUTUBE_SYNC_PROJECT_ROOT') { File.expand_path('../..', __dir__) }
      data_dir = ENV.fetch('YOUTUBE_SYNC_DATA_DIR') { File.join(project_root, 'data') }
      started_at = ENV.fetch('YOUTUBE_SYNC_BUILD_STARTED_AT', nil)

      runner = CatalogBuildRunner.new(
        project_root: project_root,
        data_dir: data_dir,
        logger: logger
      )

      runner.execute_build(
        playlist_ids: options[:playlist_ids],
        api_key: options[:api_key],
        started_at: started_at
      )
      0
    rescue StandardError => e
      logger.error("Build catalog failed: #{e.message}")
      1
    end

    def self.run_prune(options, logger)
      project_root = ENV.fetch('YOUTUBE_SYNC_PROJECT_ROOT') { File.expand_path('../..', __dir__) }
      data_dir = ENV.fetch('YOUTUBE_SYNC_DATA_DIR') { File.join(project_root, 'data') }

      pruner = ThumbnailPruner.new(project_root: project_root, data_dir: data_dir, logger: logger)
      result = pruner.prune!(delete: options[:prune_delete])

      if result[:orphans].empty?
        puts('No orphan thumbnails found.')
      elsif result[:dry_run]
        puts("Found #{result[:orphans].size} orphan thumbnail(s) (dry-run, pass --delete to remove):")
        result[:orphans].each { |path| puts("  #{path}") }
      else
        puts("Deleted #{result[:deleted].size} orphan thumbnail(s).")
      end

      0
    end
  end
end
