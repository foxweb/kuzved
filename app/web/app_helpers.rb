# frozen_string_literal: true

module YoutubeSync
  module Web
    module AppHelpers
      def logger
        @logger ||= Logger.new($stderr)
      end

      def project_root
        File.expand_path('../..', __dir__)
      end

      def data_dir
        File.join(project_root, 'data')
      end

      def ensure_data_dir!
        FileUtils.mkdir_p(data_dir)
      end

      def production?
        ENV['RACK_ENV'] == 'production'
      end

      def catalog_repository
        @catalog_repository ||= CatalogRepository.new(data_dir: data_dir, production: production?)
      end

      def catalog_build_runner
        @catalog_build_runner ||= YoutubeSync::CatalogBuildRunner.new(
          project_root: project_root,
          data_dir: data_dir,
          logger: logger,
          thumbnail_downloader: thumbnail_downloader
        )
      end

      def youtube_client
        api_key = ENV.fetch('YOUTUBE_API_KEY', nil)
        halt 400, 'Missing YOUTUBE_API_KEY in .env.local' if api_key.to_s.strip.empty?

        YoutubeSync::Client.new(
          api_key: api_key,
          open_timeout_sec: 10,
          read_timeout_sec: 30,
          retries: 5,
          logger: logger
        )
      end

      def thumbnail_downloader
        @thumbnail_downloader ||= YoutubeSync::ThumbnailDownloader.new(
          base_dir: project_root,
          logger: logger
        )
      end

      def playlist_selection_store
        @playlist_selection_store ||= YoutubeSync::PlaylistSelectionStore.new(data_dir: data_dir)
      end

      def csrf_token
        Rack::Protection::AuthenticityToken.token(session)
      end

      def site_name
        'Кузнецк и окрестности'
      end

      def site_description
        'Краеведческий видеоблог о Пензенском крае: каталог видео по районам и сёлам.'
      end

      def canonical_url
        return nil unless @catalog_page

        base = request.base_url.to_s.chomp('/')
        path = request.path_info
        path = '/' if path.nil? || path.empty?
        "#{base}#{path}"
      end
    end
  end
end
