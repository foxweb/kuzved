# frozen_string_literal: true

require 'base64'
require 'json'
require 'logger'
require 'fileutils'
require 'securerandom'
require 'sinatra/base'
require 'slim'

require_relative 'catalog_repository'
require_relative 'app_helpers'
require_relative 'view_helpers'
require_relative 'admin_helpers'
require_relative 'catalog_helpers'
require_relative '../youtube_sync/catalog_build_runner'

module YoutubeSync
  module Web
    class App < Sinatra::Base
      set :root, File.expand_path('..', __dir__)
      set :views, File.join(__dir__, 'views')
      set :public_folder, File.join(__dir__, 'public')

      configure do
        enable :logging
        enable :sessions
        set :session_secret, ENV.fetch('SESSION_SECRET') { SecureRandom.hex(64) }
        set :protection, except: :host_authorization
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
        redirect to('/admin?busy=1') unless catalog_build_runner.start_build(playlist_ids: playlist_ids, api_key: api_key)

        redirect to('/admin?building=1')
      end
    end
  end
end
