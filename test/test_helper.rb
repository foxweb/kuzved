# frozen_string_literal: true

require 'fileutils'
require 'json'
require 'tmpdir'

TEST_ROOT = File.expand_path('..', __dir__)
$LOAD_PATH.unshift TEST_ROOT

require_relative '../app/boot'
require_relative '../app/web/app'
require_relative '../app/web/catalog_repository'
require_relative '../app/youtube_sync/catalog_build_runner'

module TestHelper
  def self.fixture_catalog(data_dir, name: 'catalog-test.json', **overrides)
    payload = {
      generated_at: '2026-01-15T12:00:00Z',
      playlists: ['PL1'],
      playlists_meta: [{ id: 'PL1', title: 'Test Playlist' }],
      items: [
        {
          video_id: 'vid1',
          playlist_id: 'PL1',
          title: 'Video One',
          thumbnail_cached: true,
          thumbnails: { maxres: { url: 'https://example.com/1.jpg' } }
        },
        {
          video_id: 'vid2',
          playlist_id: 'PL1',
          title: 'Private video'
        },
        {
          video_id: 'vid1',
          playlist_id: 'PL1',
          title: 'Duplicate'
        }
      ]
    }.merge(overrides)

    path = File.join(data_dir, name)
    FileUtils.mkdir_p(data_dir)
    File.write(path, JSON.pretty_generate(payload))
    path
  end

  def self.reset_catalog_cache!
    YoutubeSync::Web::CatalogRepository.invalidate_cache!
  end
end
