# frozen_string_literal: true

require_relative 'test_helper'

class CatalogBuildRunnerTest < Minitest::Test
  def setup
    @tmpdir = Dir.mktmpdir('catalog-build-test')
    @data_dir = File.join(@tmpdir, 'data')
    FileUtils.mkdir_p(@data_dir)
    @spawned = []
    spawned = @spawned
    @runner = YoutubeSync::CatalogBuildRunner.new(
      project_root: @tmpdir,
      data_dir: @data_dir,
      logger: Logger.new(nil),
      spawn_fn: lambda { |*args, **_kwargs|
        spawned << args
        12_345
      }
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
    assert_empty @spawned
  ensure
    lock_file&.close
    FileUtils.rm_f(@runner.lock_path)
  end

  def test_start_build_spawns_cli_worker
    assert @runner.start_build(playlist_ids: %w[PL1 PL2], api_key: 'test-key')
    assert_equal 1, @spawned.size

    env = @spawned.first.first
    assert_equal 'test-key', env['YOUTUBE_API_KEY']
    assert_includes @spawned.first, '--build-catalog'
    assert_includes @spawned.first, 'PL1,PL2'

    meta = JSON.parse(File.read(@runner.lock_path))
    assert_equal 12_345, meta['pid']
    assert_equal 'building', @runner.read_status[:status]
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

  def test_atomic_write_json_temp_path_for_dotted_basename
    path = File.join(@data_dir, '.catalog-build.status.json')
    payload = { status: 'building', progress: { percent: 1 } }

    @runner.send(:atomic_write_json, path, payload)

    assert File.exist?(path)
    assert_equal 'building', JSON.parse(File.read(path))['status']

    leftovers = Dir.glob(File.join(@data_dir, '*')).select { |p| File.basename(p).include?('.tmp') }
    assert_empty leftovers

    # Temp names must not start with ".." (basename already has a leading dot).
    stem = File.basename(path).sub(/\A\.+/, '')
    bad_temp = File.join(@data_dir, "..#{stem}.#{Process.pid}.tmp")
    refute_equal bad_temp, path
    refute File.exist?(bad_temp)
  end

  def test_concurrent_write_status_does_not_raise
    errors = []
    errors_mutex = Mutex.new

    threads = 20.times.map do |index|
      Thread.new do
        @runner.send(
          :write_status,
          status: 'building',
          started_at: '2026-01-01T00:00:00Z',
          finished_at: nil,
          error: nil,
          catalog_path: nil,
          progress: {
            current: index,
            total: 20,
            percent: (index * 100 / 20),
            stage: 'downloading_thumbnails',
            message: "progress #{index}"
          }
        )
      rescue StandardError => e
        errors_mutex.synchronize { errors << e }
      end
    end
    threads.each(&:join)

    assert_empty(errors.map(&:message))
    status = @runner.read_status
    assert_equal 'building', status[:status]
    assert File.exist?(@runner.status_path)
    assert_empty(Dir.glob(File.join(@data_dir, '*.tmp')))
    assert_empty(Dir.children(@data_dir).grep(/\A\.\..*\.tmp\z/))
  end
end
