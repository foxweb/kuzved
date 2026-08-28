# frozen_string_literal: true

require_relative 'test_helper'

class CatalogBuildRunnerTest < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir('catalog-build-test')
    @data_dir = File.join(@tmpdir, 'data')
    FileUtils.mkdir_p(@data_dir)
    @runner = YoutubeSync::CatalogBuildRunner.new(
      project_root: @tmpdir,
      data_dir: @data_dir,
      logger: Logger.new(nil)
    )
  end

  def teardown
    FileUtils.remove_entry(@tmpdir)
  end

  def test_idle_status_by_default
    status = @runner.public_status
    assert_equal 'idle', status[:status]
    refute status[:building]
  end

  def test_write_and_read_build_status
    @runner.send(
      :write_status,
      status: 'building',
      started_at: '2026-01-01T00:00:00Z',
      finished_at: nil,
      error: nil,
      catalog_path: nil,
      progress: { current: 1, total: 10, percent: 10, stage: 'fetching_playlists', message: 'Test' }
    )

    status = @runner.public_status
    assert_equal 'building', status[:status]
    assert status[:building]
    assert_equal 10, status[:progress][:percent]
  end

  def test_start_build_rejects_concurrent_requests
    lock_file = File.open(@runner.lock_path, File::CREAT | File::RDWR) # rubocop:disable Style/FileOpen
    assert lock_file.flock(File::LOCK_EX)

    refute @runner.start_build(playlist_ids: ['PL1'], api_key: 'test-key')
  ensure
    lock_file&.close
    FileUtils.rm_f(@runner.lock_path)
  end

  def test_rotate_catalog_files_keeps_last_ten
    11.times do |index|
      name = format('catalog-20260101-%06d.json', index)
      File.write(File.join(@data_dir, name), '{}')
    end

    @runner.send(:rotate_catalog_files!)
    remaining = Dir.glob(File.join(@data_dir, 'catalog-*.json'))
    assert_equal 10, remaining.size
    refute(remaining.any? { |path| path.end_with?('catalog-20260101-000000.json') })
  end

  def test_public_status_hides_internals_on_success
    @runner.send(
      :write_status,
      status: 'success',
      started_at: '2026-01-01T00:00:00Z',
      finished_at: '2026-01-01T00:05:00Z',
      error: nil,
      catalog_path: 'data/catalog-test.json',
      progress: { current: 10, total: 10, percent: 100, stage: 'done', message: 'Done' }
    )

    status = @runner.public_status
    assert_equal 'success', status[:status]
    assert_equal 'data/catalog-test.json', status[:catalog_path]
    assert_nil status[:error]
  end
end
