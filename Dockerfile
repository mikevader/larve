FROM docker.io/library/ruby:4.0.10-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends build-essential
WORKDIR /src
COPY . .
RUN gem build larve.gemspec -o larve.gem \
 && gem install --no-document --install-dir /gems larve.gem \
 && rm -rf /gems/cache

FROM docker.io/library/ruby:4.0.10-slim
ENV GEM_HOME=/gems GEM_PATH=/gems:/usr/local/lib/ruby/gems/4.0.0 PATH=/gems/bin:$PATH
COPY --from=build /gems /gems
RUN useradd --uid 1000 larve
USER larve
WORKDIR /data
ENTRYPOINT ["larve"]
