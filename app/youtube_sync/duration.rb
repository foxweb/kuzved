# frozen_string_literal: true

module YoutubeSync
  class Duration
    ISO8601_RE = /\AP(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?\z/

    def self.iso8601_to_seconds(value)
      return nil if value.nil? || value.to_s.strip.empty?

      m = ISO8601_RE.match(value.to_s)
      return nil unless m

      days = (m[1] || 0).to_i
      hours = (m[2] || 0).to_i
      minutes = (m[3] || 0).to_i
      seconds = (m[4] || 0).to_i

      (days * 86_400) + (hours * 3600) + (minutes * 60) + seconds
    end
  end
end
