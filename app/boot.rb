# frozen_string_literal: true

begin
  require 'dotenv'
  Dotenv.load('.env.local', '.env')
rescue LoadError
  # optional dependency
end

begin
  require 'bundler/setup'
rescue LoadError
  # allow running without bundler in constrained environments
end

require_relative 'youtube_sync'
