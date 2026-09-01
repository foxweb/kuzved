# frozen_string_literal: true

require_relative 'test_helper'

class ViewHelpersTest < Minitest::Test
  def setup
    @helpers = Class.new do
      include YoutubeSync::Web::ViewHelpers
    end.new
  end

  def test_catalog_url_without_params
    assert_equal '/', @helpers.catalog_url
  end

  def test_catalog_url_with_playlist_and_search
    assert_equal '/?playlist_id=PL1&q=%D1%87%D0%B0%D1%81%D1%8B',
                 @helpers.catalog_url(playlist_id: 'PL1', search_query: 'часы')
  end

  def test_catalog_url_with_search_only
    assert_equal '/?q=%D1%87%D0%B0%D1%81%D1%8B', @helpers.catalog_url(search_query: 'часы')
  end

  def test_catalog_url_ignores_empty_search
    assert_equal '/?playlist_id=PL1', @helpers.catalog_url(playlist_id: 'PL1', search_query: '  ')
  end
end
