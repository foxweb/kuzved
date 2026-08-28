# frozen_string_literal: true

module YoutubeSync
  module Web
    module AdminHelpers
      def admin_username
        ENV.fetch('ADMIN_USERNAME', 'admin')
      end

      def admin_password
        ENV.fetch('ADMIN_PASSWORD', nil)
      end

      def admin_credentials_configured?
        !admin_password.to_s.strip.empty?
      end

      def secure_equal?(left, right)
        a = left.to_s
        b = right.to_s
        return false unless a.bytesize == b.bytesize

        Rack::Utils.secure_compare(a, b)
      end

      def admin_authorize!
        halt 500, 'Missing ADMIN_PASSWORD in .env.local' unless admin_credentials_configured?

        auth = request.env['HTTP_AUTHORIZATION']
        unless auth&.start_with?('Basic ')
          response['WWW-Authenticate'] = 'Basic realm="YouTube Sync Admin"'
          halt 401, 'Unauthorized'
        end

        user, pass = Base64.decode64(auth.split(' ', 2).last).split(':', 2)
        return if secure_equal?(user, admin_username) && secure_equal?(pass, admin_password)

        response['WWW-Authenticate'] = 'Basic realm="YouTube Sync Admin"'
        halt 401, 'Unauthorized'
      end
    end
  end
end
