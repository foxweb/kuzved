# frozen_string_literal: true

require 'base64'
require 'json'
require 'logger'
require 'fileutils'
require 'securerandom'
require 'sinatra/base'
require 'slim'
require 'rack/protection'

require_relative 'catalog_repository'
require_relative 'app_helpers'
require_relative 'view_helpers'
require_relative 'admin_helpers'
require_relative 'catalog_helpers'
require_relative 'immutable_image_cache'
require_relative '../youtube_sync/catalog_build_runner'
require_relative '../youtube_sync/playlist_selection_store'

module YoutubeSync
  module Web
    class App < Sinatra::Base
      set :root, File.expand_path('..', __dir__)
      set :views, File.join(__dir__, 'views')
      set :public_folder, File.join(__dir__, 'public')

      use ImmutableImageCache

      configure do
        enable :logging

        production = ENV['RACK_ENV'] == 'production'
        secret = ENV['SESSION_SECRET'].to_s.strip
        if production
          if secret.empty? || secret.bytesize < 64
            raise 'SESSION_SECRET must be set in production (min 64 bytes). ' \
                  "Generate with: ruby -rsecurerandom -e 'puts SecureRandom.hex(64)'"
          end
          set :session_secret, secret
          set :sessions, secure: true, same_site: :lax, httponly: true
        else
          set :session_secret, secret.empty? ? SecureRandom.hex(64) : secret
          set :sessions, true
        end

        # Enable real CSRF checks with deny (Sinatra default reaction is drop_session).
        set :protection, except: :host_authorization, use: :authenticity_token, reaction: :deny
      end

      helpers AppHelpers
      helpers ViewHelpers
      helpers AdminHelpers
      helpers CatalogHelpers

      before do
        response['X-Frame-Options'] = 'DENY'
        response['X-Content-Type-Options'] = 'nosniff'
        response['Referrer-Policy'] = 'strict-origin-when-cross-origin'
        admin_authorize! if request.path_info == '/admin' || request.path_info.start_with?('/admin/')
      end

      not_found do
        content_type 'text/html', charset: 'utf-8'
        case @error_kind
        when :catalog_missing
          slim :catalog_missing, layout: :layout
        else
          slim :not_found, layout: :layout
        end
      end

      error do
        status 500
        content_type 'text/html', charset: 'utf-8'
        slim :server_error, layout: :layout
      end

      get '/health' do
        payload = health_payload
        http_status =
          case payload[:status]
          when 'error' then 503
          else 200
          end

        status http_status
        content_type :json
        JSON.generate(payload)
      end

      get '/thumbnails/:id.jpg' do
        vid = params[:id].to_s.gsub(/[^0-9A-Za-z_-]/, '')
        path = File.join(project_root, 'data', 'thumbnails', "#{vid}.jpg")
        halt 404 unless File.exist?(path)
        content_type 'image/jpeg'
        cache_control :public, max_age: 31_536_000, immutable: true
        send_file path
      end

      get '/' do
        prepare_catalog!
        slim :catalog
      end

      get '/catalog' do
        qs = normalize_catalog_query(request.GET)
        redirect to(qs.empty? ? '/' : "/?#{Rack::Utils.build_query(qs)}")
      end

      get '/admin' do
        @latest_catalog = catalog_repository.latest_catalog_path
        @catalog_generated_at = catalog_repository.latest_generated_at
        @build_status = catalog_build_runner.public_status
        slim :admin
      end

      get '/admin/status' do
        content_type :json
        JSON.generate(catalog_build_runner.public_status)
      end

      get '/admin/playlists' do
        @channel_id = ENV.fetch('YOUTUBE_CHANNEL_ID', nil) || ENV.fetch('CHANNEL_ID', nil)
        halt 400, 'Missing YOUTUBE_CHANNEL_ID (or CHANNEL_ID) in .env.local' if @channel_id.to_s.strip.empty?

        @playlists = youtube_client.fetch_playlists_for_channel(@channel_id).sort_by { |p| p[:title].to_s.downcase }
        @selected_playlist_ids = playlist_selection_store.load_ids
        @build_status = catalog_build_runner.public_status
        slim :playlists
      end

      post '/admin/catalog' do
        playlist_ids = Array(params[:playlist_ids]).map(&:to_s).map(&:strip).reject(&:empty?).uniq
        halt 400, 'No playlists selected' if playlist_ids.empty?

        api_key = ENV.fetch('YOUTUBE_API_KEY', nil)
        halt 400, 'Missing YOUTUBE_API_KEY in .env.local' if api_key.to_s.strip.empty?

        redirect to('/admin?busy=1') if catalog_build_runner.building?

        ensure_data_dir!
        playlist_selection_store.save_ids(playlist_ids)
        redirect to('/admin?busy=1') unless catalog_build_runner.start_build(playlist_ids: playlist_ids, api_key: api_key)

        redirect to('/admin?building=1')
      end
    end
  end
end
