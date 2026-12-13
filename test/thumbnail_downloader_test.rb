# frozen_string_literal: true

require_relative 'test_helper'

class ThumbnailDownloaderTest < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir('thumb-dl-test')
    @logger = Logger.new(nil)
    @downloader = YoutubeSync::ThumbnailDownloader.new(base_dir: @tmpdir, logger: @logger, pool_size: 2)
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
  end

  def test_cached_skips_download
    path = @downloader.local_path('vid1')
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, 'existing')

    result = @downloader.download(
      video_id: 'vid1',
      thumbnails: { maxres: { url: 'https://i.ytimg.com/vi/vid1/maxresdefault.jpg' } }
    )

    assert_equal path, result
    assert_equal 'existing', File.read(path)
  end

  def test_download_many_skips_existing
    path = @downloader.local_path('vid2')
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, 'cached')

    completed = []
    @downloader.download_many(
      [{ video_id: 'vid2', thumbnails: { maxres: { url: 'https://i.ytimg.com/vi/vid2/maxresdefault.jpg' } } }]
    ) { |entry| completed << entry[:video_id] }

    assert_equal ['vid2'], completed
    assert_equal 'cached', File.read(path)
  end
end
