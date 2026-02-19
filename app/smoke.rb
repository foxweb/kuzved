# frozen_string_literal: true

require 'rack/mock'
require_relative '/Users/foxweb/work/foxweb/youtube-sync/app/boot'
require_relative '/Users/foxweb/work/foxweb/youtube-sync/app/web/app'

app = YoutubeSync::Web::App

res = Rack::MockRequest.new(app).get('/')
puts "GET /        => #{res.status}"
puts res.body.include?('Обновление от') ? '  has latest_catalog label' : '  no latest_catalog (no files yet?)'

res2 = Rack::MockRequest.new(app).get('/catalog')
puts "GET /catalog => #{res2.status}"
puts "  has video-card: #{res2.body.include?('video-card')}"
