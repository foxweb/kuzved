# frozen_string_literal: true

require 'base64'
require 'rack/mock'
require_relative 'test_helper'

class CsrfProtectionTest < Minitest::Test
  def setup
    @password = 'test-admin-password'
    @previous_password = ENV.fetch('ADMIN_PASSWORD', nil)
    @previous_api_key = ENV.fetch('YOUTUBE_API_KEY', nil)
    ENV['ADMIN_PASSWORD'] = @password
    ENV['YOUTUBE_API_KEY'] = 'test-api-key'
    TestHelper.reset_catalog_cache!

    @spawned = []
    spawned = @spawned
    selection_dir = Dir.mktmpdir('csrf-selection')
    @selection_dir = selection_dir

    @app = Class.new(YoutubeSync::Web::App) do
      get '/__csrf_token' do
        content_type 'text/plain'
        csrf_token
      end

      helpers do
        define_method(:catalog_build_runner) do
          @catalog_build_runner ||= begin
            runner = Object.new
            runner.define_singleton_method(:building?) { false }
            runner.define_singleton_method(:start_build) do |playlist_ids:, api_key:|
              spawned << { playlist_ids: playlist_ids, api_key: api_key }
              true
            end
            runner
          end
        end

        define_method(:playlist_selection_store) do
          @playlist_selection_store ||= YoutubeSync::PlaylistSelectionStore.new(data_dir: selection_dir)
        end

        define_method(:ensure_data_dir!) { true }
      end
    end
  end

  def teardown
    if @previous_password
      ENV['ADMIN_PASSWORD'] = @previous_password
    else
      ENV.delete('ADMIN_PASSWORD')
    end
    if @previous_api_key
      ENV['YOUTUBE_API_KEY'] = @previous_api_key
    else
      ENV.delete('YOUTUBE_API_KEY')
    end
    FileUtils.remove_entry(@selection_dir) if @selection_dir && File.directory?(@selection_dir)
  end

  def test_post_admin_catalog_rejects_missing_csrf
    res = post_catalog(token: nil, cookie: nil)
    assert_equal 403, res.status
  end

  def test_post_admin_catalog_rejects_wrong_csrf
    token, cookie = fetch_csrf
    res = post_catalog(token: "#{token}x", cookie: cookie)
    assert_equal 403, res.status
  end

  def test_post_admin_catalog_accepts_valid_csrf
    token, cookie = fetch_csrf
    res = post_catalog(token: token, cookie: cookie, playlist_ids: %w[PL1 PL2])

    assert_includes [302, 303], res.status
    assert_match(%r{/admin\?building=1}, res['Location'])
    assert_equal 1, @spawned.size
    assert_equal %w[PL1 PL2], @spawned.first[:playlist_ids]
    assert_equal %w[PL1 PL2], YoutubeSync::PlaylistSelectionStore.new(data_dir: @selection_dir).load_ids
  end

  private

  def basic_auth
    "Basic #{Base64.strict_encode64("admin:#{@password}")}"
  end

  def fetch_csrf
    res = Rack::MockRequest.new(@app).get(
      '/__csrf_token',
      'HTTP_AUTHORIZATION' => basic_auth
    )
    assert_equal 200, res.status
    cookie = Array(res.headers['Set-Cookie']).join("\n")
    [res.body, cookie]
  end

  def post_catalog(token:, cookie:, playlist_ids: ['PL1'])
    params = { 'playlist_ids' => playlist_ids }
    params['authenticity_token'] = token unless token.nil?

    headers = { 'HTTP_AUTHORIZATION' => basic_auth, params: params }
    headers['HTTP_COOKIE'] = cookie if cookie

    Rack::MockRequest.new(@app).post('/admin/catalog', headers)
  end
end
