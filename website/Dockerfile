FROM hexpm/elixir:1.18.1-erlang-27.2-alpine-3.21.0

RUN apk add --no-cache build-base git
ENV MIX_ENV=prod
WORKDIR /app/website
RUN mix local.hex --force && mix local.rebar --force

COPY framework/mix.exs /app/framework/
COPY framework/lib /app/framework/lib
COPY website/mix.exs website/mix.lock ./
RUN mix deps.get --only prod && mix deps.compile

COPY VERSION /app/
COPY examples/catalog.exs /app/examples/
COPY examples/blog/priv/posts/*.md /app/examples/blog/priv/posts/
COPY website/priv ./priv
COPY website/src ./src
RUN mix nex.build

EXPOSE 4000
CMD ["mix", "nex.start", "--host", "0.0.0.0", "--port", "4000"]
