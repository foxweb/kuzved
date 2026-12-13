# frozen_string_literal: true

require_relative 'test_helper'

class ThumbnailPrunerTest < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir('thumb-prune-test')
    @data_dir = File.join(@tmpdir, 'data')
    @thumbs = File.join(@data_dir, 'thumbnails')
    FileUtils.mkdir_p(@thumbs)
    TestHelper.fixture_catalog(@data_dir, items: [
                                 { video_id: 'keep1', playlist_id: 'PL1', title: 'Keep' },
                                 { video_id: 'keep2', playlist_id: 'PL1', title: 'Keep 2' }
                               ])
    File.write(File.join(@thumbs, 'keep1.jpg'), 'a')
    File.write(File.join(@thumbs, 'keep2.jpg'), 'b')
    File.write(File.join(@thumbs, 'orphan.jpg'), 'c')
    @pruner = YoutubeSync::ThumbnailPruner.new(
      project_root: @tmpdir,
      data_dir: @data_dir,
      logger: Logger.new(nil)
    )
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
  end

  def test_dry_run_lists_orphans_without_deleting
    result = @pruner.prune!(delete: false)
    assert result[:dry_run]
    assert_equal 1, result[:orphans].size
    assert result[:orphans].first.end_with?('orphan.jpg')
    assert File.exist?(File.join(@thumbs, 'orphan.jpg'))
  end

  def test_delete_removes_orphans_only
    result = @pruner.prune!(delete: true)
    refute result[:dry_run]
    assert_equal 1, result[:deleted].size
    refute File.exist?(File.join(@thumbs, 'orphan.jpg'))
    assert File.exist?(File.join(@thumbs, 'keep1.jpg'))
    assert File.exist?(File.join(@thumbs, 'keep2.jpg'))
  end
end
