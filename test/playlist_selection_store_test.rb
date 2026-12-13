# frozen_string_literal: true

require_relative 'test_helper'

class PlaylistSelectionStoreTest < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir('playlist-sel-test')
    @store = YoutubeSync::PlaylistSelectionStore.new(data_dir: @tmpdir)
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
  end

  def test_save_and_load_ids
    @store.save_ids(%w[PL1 PL2 PL1])
    assert_equal %w[PL1 PL2], @store.load_ids
  end

  def test_empty_when_missing
    assert_equal [], @store.load_ids
  end
end
