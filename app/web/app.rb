# frozen_string_literal: true

require 'base64'
require 'json'
require 'logger'
require 'fileutils'
require 'sinatra/base'
require 'slim'

module YoutubeSync
  module Web
    class App < Sinatra::Base
      set :root, File.expand_path('..', __dir__)
      set :views, File.join(__dir__, 'views')
      set :public_folder, File.join(__dir__, 'public')

      configure do
        enable :logging
      end

      helpers do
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

        def playlist_cache_dir
          File.join(data_dir, 'playlists')
        end

        def ensure_playlist_cache_dir!
          FileUtils.mkdir_p(playlist_cache_dir)
        end

        def sanitize_playlist_id(value)
          value.to_s.gsub(/[^0-9A-Za-z_-]/, '')
        end

        CATALOG_FILENAME_RE = /\Acatalog-(\d{8})-(\d{6})\.json\z/

        def catalog_timestamp_from_path(path)
          basename = File.basename(path)
          match = basename.match(CATALOG_FILENAME_RE)
          return nil unless match

          Time.strptime("#{match[1]}#{match[2]}", '%Y%m%d%H%M%S')
        rescue ArgumentError
          nil
        end

        def latest_catalog_path
          files = Dir.glob(File.join(data_dir, 'catalog-*.json'))
          files.max_by { |f| catalog_timestamp_from_path(f) || Time.at(0) }
        end

        def catalog_url(playlist_id: nil)
          pid = playlist_id.to_s.strip
          return '/' if pid.empty? || pid == 'all'

          "/?#{Rack::Utils.build_query(playlist_id: pid)}"
        end

        def normalize_catalog_query(query)
          qs = query.reject { |key, _| key == 'file' }
          pid = qs['playlist_id'].to_s.strip
          qs = qs.reject { |key, _| key == 'playlist_id' } if pid.empty? || pid == 'all'
          qs
        end

        def strip_legacy_file_param!
          return unless params.key?('file')

          qs = normalize_catalog_query(request.GET)
          redirect to(qs.empty? ? '/' : "/?#{Rack::Utils.build_query(qs)}")
        end

        def parse_json_file(path)
          JSON.parse(File.read(path), symbolize_names: true)
        rescue Errno::ENOENT
          halt 404, "JSON file not found: #{path}"
        rescue JSON::ParserError => e
          halt 422, "Invalid JSON: #{e.message}"
        end

        def duration_hms(seconds)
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

        def human_time(value)
          return nil if value.nil? || value.to_s.strip.empty?

          Time.parse(value.to_s).getlocal.strftime('%d.%m.%Y %H:%M')
        rescue ArgumentError
          value.to_s
        end

        def best_thumb(thumbnails)
          return nil unless thumbnails.is_a?(Hash)

          %w[maxres standard high medium default].each do |k|
            t = thumbnails[k] || thumbnails[k.to_sym]
            return t[:url] if t.is_a?(Hash) && t[:url]
          end
          nil
        end

        def display_title(item)
          raw = item.is_a?(Hash) ? (item['title'] || item[:title]) : nil
          cleaned = YoutubeSync::Helpers.clean_video_title(raw)
          cleaned && !cleaned.empty? ? cleaned : (item['video_id'] || item[:video_id])
        end

        def thumbnails_dir
          File.join(project_root, 'data', 'thumbnails')
        end

        def local_thumbnail_url(video_id)
          vid = video_id.to_s.gsub(/[^0-9A-Za-z_-]/, '')
          return nil if vid.empty?

          File.exist?(File.join(thumbnails_dir, "#{vid}.jpg")) ? "/thumbnails/#{vid}.jpg" : nil
        end

        def thumb_src(item)
          # binding.pry
          local_thumbnail_url(item[:video_id]) || best_thumb(item[:thumbnails])
        end

        def item_video_id(item)
          return '' unless item.is_a?(Hash)

          (item['video_id'] || item[:video_id]).to_s.strip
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

        def thumbnail_downloader
          @thumbnail_downloader ||= YoutubeSync::ThumbnailDownloader.new(
            base_dir: project_root,
            logger: logger
          )
        end

        def admin_username
          ENV.fetch('ADMIN_USERNAME', 'admin')
        end

        def admin_password
          ENV.fetch('ADMIN_PASSWORD', nil)
        end

        def admin_credentials_configured?
          !admin_password.to_s.strip.empty?
        end

        def secure_equal?(left, right)
          a = left.to_s
          b = right.to_s
          return false unless a.bytesize == b.bytesize

          Rack::Utils.secure_compare(a, b)
        end

        def admin_authorize!
          halt 500, 'Missing ADMIN_PASSWORD in .env.local' unless admin_credentials_configured?

          auth = request.env['HTTP_AUTHORIZATION']
          unless auth&.start_with?('Basic ')
            response['WWW-Authenticate'] = 'Basic realm="YouTube Sync Admin"'
            halt 401, 'Unauthorized'
          end

          user, pass = Base64.decode64(auth.split(' ', 2).last).split(':', 2)
          unless secure_equal?(user, admin_username) && secure_equal?(pass, admin_password)
            response['WWW-Authenticate'] = 'Basic realm="YouTube Sync Admin"'
            halt 401, 'Unauthorized'
          end
        end

        def prepare_catalog!
          @catalog_page = true
          path = latest_catalog_path
          halt 404, 'Каталог ещё не создан. Выберите плейлисты и соберите каталог.' unless path

          data = parse_json_file(path)
          @generated_at = data[:generated_at]
          @playlists = data[:playlists] || []
          @playlists_meta = data[:playlists_meta] || []
          @items = data[:items] || []

          @items = @items.reject do |x|
            title = x.is_a?(Hash) ? (x['title'] || x[:title]).to_s : ''
            title.casecmp('Private video').zero?
          end

          @all_items_count = @items.map { |x| item_video_id(x) }.reject(&:empty?).uniq.size

          meta_by_id =
            if @playlists_meta.is_a?(Array)
              @playlists_meta.each_with_object({}) do |m, acc|
                next unless m.is_a?(Hash)

                pid = (m['playlist_id'] || m['id'] || m[:playlist_id] || m[:id]).to_s.strip
                next if pid.empty?

                acc[pid] = {
                  id: pid,
                  title: (m['title'] || m[:title]).to_s.strip,
                  file: (m['file'] || m[:file]).to_s.strip
                }
              end
            else
              {}
            end

          playlist_ids_from_items =
            @items
            .map { |x| x.is_a?(Hash) ? (x['playlist_id'] || x[:playlist_id]) : nil }
            .compact
            .map(&:to_s)
            .map(&:strip)
            .reject(&:empty?)
            .uniq

          ids = (@playlists + playlist_ids_from_items).map(&:to_s).map(&:strip).reject(&:empty?).uniq
          @playlist_title_by_id = meta_by_id.transform_values { |v| v[:title] }

          @counts_by_playlist = @items.each_with_object(Hash.new(0)) do |x, acc|
            pid = x.is_a?(Hash) ? (x['playlist_id'] || x[:playlist_id]).to_s : ''
            acc[pid] += 1 unless pid.empty?
          end

          @playlist_options = ids.map do |pid|
            title = meta_by_id.dig(pid, :title)
            title = pid if title.nil? || title.empty?
            { id: pid, title: title, count: @counts_by_playlist[pid] }
          end
          @playlist_options.sort_by! { |x| x[:title].to_s.downcase }

          @playlist_filter = params[:playlist_id].to_s.strip
          @playlist_filter = '' if @playlist_filter == 'all'

          unless @playlist_filter.empty?
            @items = @items.select do |x|
              pid = x.is_a?(Hash) ? (x['playlist_id'] || x[:playlist_id]) : nil
              pid.to_s == @playlist_filter
            end
          else
            @items = dedupe_items_by_video_id(@items)
          end
        end
      end

      before do
        admin_authorize! if request.path_info == '/admin' || request.path_info.start_with?('/admin/')
      end

      get '/health' do
        content_type 'text/plain'
        'ok'
      end

      get '/thumbnails/:id.jpg' do
        vid = params[:id].to_s.gsub(/[^0-9A-Za-z_-]/, '')
        path = File.join(project_root, 'data', 'thumbnails', "#{vid}.jpg")
        halt 404 unless File.exist?(path)
        content_type 'image/jpeg'
        send_file path
      end

      get '/' do
        strip_legacy_file_param!
        prepare_catalog!
        slim :catalog
      end

      get '/catalog' do
        qs = normalize_catalog_query(request.GET)
        redirect to(qs.empty? ? '/' : "/?#{Rack::Utils.build_query(qs)}")
      end

      get '/admin' do
        @latest_catalog = latest_catalog_path
        slim :admin
      end

      get '/admin/playlists' do
        @channel_id = ENV.fetch('YOUTUBE_CHANNEL_ID', nil) || ENV.fetch('CHANNEL_ID', nil)
        halt 400, 'Missing YOUTUBE_CHANNEL_ID (or CHANNEL_ID) in .env.local' if @channel_id.to_s.strip.empty?

        api_key = ENV.fetch('YOUTUBE_API_KEY', nil)
        halt 400, 'Missing YOUTUBE_API_KEY in .env.local' if api_key.to_s.strip.empty?

        client = YoutubeSync::Client.new(
          api_key: api_key,
          open_timeout_sec: 10,
          read_timeout_sec: 30,
          retries: 5,
          logger: logger
        )

        @playlists = client.fetch_playlists_for_channel(@channel_id).sort_by { |p| p[:title].to_s.downcase }
        slim :playlists
      end

      post '/admin/catalog' do
        api_key = ENV.fetch('YOUTUBE_API_KEY', nil)
        halt 400, 'Missing YOUTUBE_API_KEY in .env.local' if api_key.to_s.strip.empty?

        playlist_ids = Array(params[:playlist_ids]).map(&:to_s).map(&:strip).reject(&:empty?).uniq
        halt 400, 'No playlists selected' if playlist_ids.empty?

        client = YoutubeSync::Client.new(
          api_key: api_key,
          open_timeout_sec: 10,
          read_timeout_sec: 30,
          retries: 5,
          logger: logger
        )
        builder = YoutubeSync::CatalogBuilder.new(
          client: client,
          logger: logger,
          thumbnail_downloader: thumbnail_downloader
        )

        playlist_meta =
          client
          .fetch_playlists_by_ids(playlist_ids)
          .each_with_object({}) do |pl, acc|
            pid = pl[:playlist_id].to_s
            acc[pid] = pl
          end

        ensure_data_dir!
        ensure_playlist_cache_dir!

        playlists_meta = playlist_ids.map do |pid|
          safe_pid = sanitize_playlist_id(pid)
          file_rel = "data/playlists/#{safe_pid}.json"
          title = playlist_meta.dig(pid, :title).to_s

          items_for_one = builder.build(playlist_ids: [pid], sort: true)
          one_output = {
            generated_at: Time.now.utc.iso8601,
            playlists: [pid],
            playlists_meta: [{ id: pid, title: title }],
            items: items_for_one
          }
          File.write(File.join(project_root, file_rel), JSON.pretty_generate(one_output))

          { id: pid, title: title, file: file_rel }
        end

        items = builder.build(playlist_ids: playlist_ids, sort: true)

        output = {
          generated_at: Time.now.utc.iso8601,
          playlists: playlist_ids,
          playlists_meta: playlists_meta,
          items: items
        }

        fname = "data/catalog-#{Time.now.utc.strftime('%Y%m%d-%H%M%S')}.json"
        File.write(File.join(project_root, fname), JSON.pretty_generate(output))

        redirect to('/')
      end
    end
  end
end
