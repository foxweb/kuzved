# frozen_string_literal: true

require 'rack/mock'
require_relative 'test_helper'

class HealthEndpointTest < Minitest::Test
  def setup
    @app = YoutubeSync::Web::App
    TestHelper.reset_catalog_cache!
  end

  def test_health_returns_json_with_status
    res = Rack::MockRequest.new(@app).get('/health')
    assert_equal 200, res.status
    assert_equal 'application/json', res.content_type

    payload = JSON.parse(res.body)
    assert_includes %w[ok degraded error], payload['status']
    assert payload['checks'].key?('data_dir_writable')
    assert payload['checks'].key?('catalog_present')
    assert payload['checks'].key?('build_stuck')
    assert payload['checks'].key?('build_in_progress')
  end

  def test_admin_status_requires_auth
    res = Rack::MockRequest.new(@app).get('/admin/status')
    assert_equal 401, res.status
  end
end
