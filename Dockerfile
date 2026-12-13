# syntax=docker/dockerfile:1

FROM ruby:4.0.10-slim

WORKDIR /app

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential curl && \
    rm -rf /var/lib/apt/lists/*

COPY Gemfile Gemfile.lock ./
RUN bundle config set --local deployment 'true' && \
    bundle config set --local without 'development:test' && \
    bundle install && \
    rm -rf /usr/local/bundle/cache/*.gem

COPY . .

RUN mkdir -p data/thumbnails data/playlists && \
    useradd --create-home --shell /bin/bash --uid 1000 app && \
    chown -R app:app /app

USER app

ENV PORT=4567 \
    RACK_ENV=production

EXPOSE 4567

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:${PORT}/health" > /dev/null || exit 1

CMD ["sh", "-c", "exec bundle exec rackup -o 0.0.0.0 -p ${PORT} config.ru"]
