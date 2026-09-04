# frozen_string_literal: true

require_relative 'test_helper'

class CatalogRepositoryTest < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir('catalog-repo-test')
    @repo = YoutubeSync::Web::CatalogRepository.new(data_dir: @tmpdir, production: true)
    TestHelper.reset_catalog_cache!
  end

  def teardown
    TestHelper.reset_catalog_cache!
    FileUtils.remove_entry(@tmpdir)
  end

  def test_prepare_view_all_dedupes_and_counts
    TestHelper.fixture_catalog(@tmpdir)

    view = @repo.prepare_view(playlist_filter: 'all')
    assert_equal 1, view[:items].size
    assert_equal 1, view[:all_items_count]
    assert_equal 'Test Playlist', view[:playlist_options].first[:title]
  end

  def test_playlist_options_sorted_by_count_desc
    TestHelper.fixture_catalog(
      @tmpdir,
      items: [
        { video_id: 'v1', playlist_id: 'PL1', title: 'A' },
        { video_id: 'v2', playlist_id: 'PL2', title: 'B' },
        { video_id: 'v3', playlist_id: 'PL2', title: 'C' },
        { video_id: 'v4', playlist_id: 'PL2', title: 'D' },
        { video_id: 'v5', playlist_id: 'PL3', title: 'E' },
        { video_id: 'v6', playlist_id: 'PL3', title: 'F' }
      ],
      playlists: %w[PL1 PL2 PL3],
      playlists_meta: [
        { id: 'PL1', title: 'Alpha' },
        { id: 'PL2', title: 'Beta' },
        { id: 'PL3', title: 'Gamma' }
      ]
    )

    view = @repo.prepare_view(playlist_filter: 'all')
    titles = view[:playlist_options].map { |opt| opt[:title] }
    counts = view[:playlist_options].map { |opt| opt[:count] }

    assert_equal %w[Beta Gamma Alpha], titles
    assert_equal [3, 2, 1], counts
  end

  def test_prepare_view_filters_by_playlist
    TestHelper.fixture_catalog(
      @tmpdir,
      items: [
        { video_id: 'v1', playlist_id: 'PL1', title: 'A' },
        { video_id: 'v2', playlist_id: 'PL2', title: 'B' }
      ],
      playlists: %w[PL1 PL2],
      playlists_meta: [
        { id: 'PL1', title: 'One' },
        { id: 'PL2', title: 'Two' }
      ]
    )

    view = @repo.prepare_view(playlist_filter: 'PL2')
    assert_equal 1, view[:items].size
    assert_equal 'v2', view[:items].first[:video_id]
  end

  def test_invalid_playlist_filter
    TestHelper.fixture_catalog(@tmpdir)

    view = @repo.prepare_view(playlist_filter: 'PL-missing')
    assert view[:invalid_playlist_filter]
  end

  def test_base_view_cache_reused_for_filters
    TestHelper.fixture_catalog(@tmpdir)

    first = @repo.prepare_view(playlist_filter: 'all')
    cache = YoutubeSync::Web::CatalogRepository.cache
    assert cache[:base_view]

    second = @repo.prepare_view(playlist_filter: 'PL1')
    assert_same cache, YoutubeSync::Web::CatalogRepository.cache
    refute_empty second[:items]
    refute_empty first[:items]
  end

  def test_latest_generated_at
    TestHelper.fixture_catalog(@tmpdir)
    assert_equal '2026-01-15T12:00:00Z', @repo.latest_generated_at
  end
end
