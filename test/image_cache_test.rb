# frozen_string_literal: true

require 'rack/mock'
require_relative 'test_helper'

class ImageCacheTest < Minitest::Test
  def setup
    @app = YoutubeSync::Web::App
    @thumb_dir = File.join(TEST_ROOT, 'data', 'thumbnails')
    @thumb_path = File.join(@thumb_dir, 'cachetestvid.jpg')
    FileUtils.mkdir_p(@thumb_dir)
    File.binwrite(@thumb_path, "\xFF\xD8\xFF\xD9")
  end

  def teardown
    FileUtils.rm_f(@thumb_path)
  end

  def test_thumbnail_is_cached_forever
    res = Rack::MockRequest.new(@app).get('/thumbnails/cachetestvid.jpg')
    assert_equal 200, res.status
    assert_cache_forever res['Cache-Control']
  end

  def test_missing_thumbnail_is_not_cached_forever
    res = Rack::MockRequest.new(@app).get('/thumbnails/missing-cache-test.jpg')
    assert_equal 404, res.status
    refute_match(/immutable/, res['Cache-Control'].to_s)
  end

  def test_public_image_is_cached_forever
    res = Rack::MockRequest.new(@app).get('/images/youtube.svg')
    assert_equal 200, res.status
    assert_cache_forever res['Cache-Control']
  end

  def test_html_is_not_cached_as_immutable
    res = Rack::MockRequest.new(@app).get('/health')
    refute_match(/immutable/, res['Cache-Control'].to_s)
  end

  private

  def assert_cache_forever(header)
    assert_match(/public/, header)
    assert_match(/max-age=31536000/, header)
    assert_match(/immutable/, header)
  end
end
