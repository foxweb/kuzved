# frozen_string_literal: true

require_relative 'app/boot'
require_relative 'app/web/app'

run YoutubeSync::Web::App
