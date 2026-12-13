# frozen_string_literal: true

require 'json'
require 'fileutils'

module YoutubeSync
  class PlaylistSelectionStore
    BASENAME = '.last-playlist-selection.json'

    def initialize(data_dir:)
      @data_dir = data_dir
      @path = File.join(data_dir, BASENAME)
    end

    def load_ids
      return [] unless File.exist?(@path)

      data = JSON.parse(File.read(@path))
      Array(data['playlist_ids'] || data[:playlist_ids]).map(&:to_s).map(&:strip).reject(&:empty?).uniq
    rescue JSON::ParserError, Errno::ENOENT
      []
    end

    def save_ids(playlist_ids)
      ids = Array(playlist_ids).map(&:to_s).map(&:strip).reject(&:empty?).uniq
      FileUtils.mkdir_p(@data_dir)
      payload = {
        playlist_ids: ids,
        updated_at: Time.now.utc.iso8601
      }
      atomic_write_json(@path, payload)
      ids
    end

    private

    def atomic_write_json(path, data)
      dir = File.dirname(path)
      FileUtils.mkdir_p(dir)
      temp = File.join(dir, ".#{File.basename(path)}.#{Process.pid}.tmp")
      File.write(temp, JSON.pretty_generate(data))
      File.rename(temp, path)
    end
  end
end
