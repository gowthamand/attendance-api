FROM ruby:2.6.10

ENV RAILS_ENV=production \
    BUNDLE_WITHOUT=development:test

RUN gem install bundler -v 2.4.22

WORKDIR /app

COPY Gemfile Gemfile.lock* ./
RUN bundle _2.4.22_ config set without "$BUNDLE_WITHOUT" && bundle _2.4.22_ install --jobs 4 --retry 3

COPY . .

EXPOSE 3000

ENTRYPOINT ["bash", "/app/bin/docker-entrypoint"]
CMD ["bash", "-lc", "bundle exec rails server -b 0.0.0.0 -p ${PORT:-3000}"]
