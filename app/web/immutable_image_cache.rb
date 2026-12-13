# frozen_string_literal: true

module YoutubeSync
  module Web
    # Thumbnails and icons never change; tell browsers to keep them forever.
    class ImmutableImageCache
      CACHE_CONTROL = 'public, max-age=31536000, immutable'
      IMAGE_CONTENT_TYPE = %r{\Aimage/}

      def initialize(app)
        @app = app
      end

      def call(env)
        status, headers, body = @app.call(env)
        return [status, headers, body] unless status == 200
        return [status, headers, body] unless image_response?(headers)

        headers = headers.dup
        headers['cache-control'] = CACHE_CONTROL
        [status, headers, body]
      end

      private

      def image_response?(headers)
        content_type = headers['content-type'] || headers['Content-Type']
        content_type.to_s.match?(IMAGE_CONTENT_TYPE)
      end
    end
  end
end
