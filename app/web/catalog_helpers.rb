# frozen_string_literal: true

module YoutubeSync
  module Web
    module CatalogHelpers
      def prepare_catalog!
        @catalog_page = true
        view = catalog_repository.prepare_view(playlist_filter: params[:playlist_id])
      rescue CatalogRepository::CatalogNotFoundError
        @error_kind = :catalog_missing
        halt 404
      rescue CatalogRepository::CatalogParseError
        status 422
        halt slim :catalog_invalid, layout: :layout
      else
        unless view
          @error_kind = :catalog_missing
          halt 404
        end
        redirect to('/') if view[:invalid_playlist_filter]

        @generated_at = view[:generated_at]
        @playlists = view[:playlists]
        @playlists_meta = view[:playlists_meta]
        @items = view[:items]
        @all_items_count = view[:all_items_count]
        @playlist_options = view[:playlist_options]
        @playlist_filter = view[:playlist_filter]
        @search_query = params[:q].to_s.strip
      end

      def health_payload
        issues = []
        degraded = []

        append_health_data_dir_check!(issues)
        append_health_catalog_check!(degraded)
        append_health_build_check!(issues, degraded)

        {
          status: health_status(issues, degraded),
          checks: health_checks(issues),
          issues: issues,
          degraded: degraded.reject { |d| d[:code] == 'catalog_present' }
        }
      end

      private

      def append_health_data_dir_check!(issues)
        ensure_data_dir!
        probe = File.join(data_dir, ".health-#{Process.pid}")
        File.write(probe, 'ok')
        FileUtils.rm_f(probe)
      rescue StandardError => e
        issues << { code: 'data_dir_not_writable', message: e.message }
      end

      def append_health_catalog_check!(degraded)
        degraded << if catalog_repository.latest_catalog_path
                      { code: 'catalog_present', message: 'Каталог найден' }
                    else
                      { code: 'catalog_missing', message: 'Каталог ещё не создан' }
                    end
      end

      def append_health_build_check!(issues, degraded)
        if catalog_build_runner.stuck?
          issues << { code: 'build_stuck', message: 'Сборка каталога зависла' }
        elsif catalog_build_runner.building?
          degraded << { code: 'build_in_progress', message: 'Идёт сборка каталога' }
        end
      end

      def health_status(issues, degraded)
        return 'error' if issues.any?
        return 'degraded' if degraded.any? { |d| d[:code] == 'catalog_missing' }
        return 'degraded' if degraded.any? { |d| d[:code] == 'build_in_progress' }

        'ok'
      end

      def health_checks(issues)
        {
          data_dir_writable: issues.none? { |i| i[:code] == 'data_dir_not_writable' },
          catalog_present: !catalog_repository.latest_catalog_path.nil?,
          build_stuck: catalog_build_runner.stuck?,
          build_in_progress: catalog_build_runner.building?
        }
      end
    end
  end
end
