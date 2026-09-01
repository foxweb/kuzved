# frozen_string_literal: true

require_relative 'test_helper'

class CatalogBuilderTest < Minitest::Test
  def setup
    @builder = YoutubeSync::CatalogBuilder.new(
      client: nil,
      logger: Logger.new(nil)
    )
  end

  def test_card_from_video_includes_tags
    snippet = Struct.new(:tags, :title, :published_at, :thumbnails).new(
      %w[часы село],
      'Test Video',
      nil,
      nil
    )
    video = Struct.new(:id, :snippet, :content_details, :statistics).new(
      'vid1',
      snippet,
      nil,
      nil
    )
    meta = { playlist_id: 'PL1' }

    card = @builder.send(:card_from_video, video, meta)

    assert_equal %w[часы село], card[:tags]
  end

  def test_card_from_fallback_has_empty_tags
    meta = { playlist_id: 'PL1', fallback_title: 'Deleted video' }

    card = @builder.send(:card_from_fallback, 'vid1', meta)

    assert_equal [], card[:tags]
  end
end
