# frozen_string_literal: true

require 'rack/mock'
require_relative 'test_helper'

class ErrorPagesTest < Minitest::Test
  def setup
    @app = YoutubeSync::Web::App
    TestHelper.reset_catalog_cache!
    @empty_data = Dir.mktmpdir('empty-catalog')
  end

  def teardown
    FileUtils.remove_entry(@empty_data) if @empty_data && File.directory?(@empty_data)
    TestHelper.reset_catalog_cache!
  end

  def test_unknown_route_renders_branded_not_found
    res = Rack::MockRequest.new(@app).get('/no-such-page')
    assert_equal 404, res.status
    assert_includes res.body, 'Страница не найдена'
    assert_includes res.body, 'Кузнецк и окрестности'
  end

  def test_missing_catalog_renders_branded_page
    empty_data = @empty_data
    subclass = Class.new(@app)
    subclass.helpers do
      define_method(:data_dir) { empty_data }
      define_method(:catalog_repository) do
        @catalog_repository ||= YoutubeSync::Web::CatalogRepository.new(
          data_dir: empty_data,
          production: false
        )
      end
    end

    res = Rack::MockRequest.new(subclass).get('/')
    assert_equal 404, res.status
    assert_includes res.body, 'Каталог ещё не собран'
    assert_includes res.body, '/admin'
  end

  def test_robots_txt_disallows_admin
    res = Rack::MockRequest.new(@app).get('/robots.txt')
    assert_equal 200, res.status
    assert_includes res.body, 'Disallow: /admin'
    assert_includes res.body, 'Allow: /'
  end
end
