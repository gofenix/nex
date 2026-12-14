FROM elixir:1.18-alpine

RUN apk add --no-cache build-base git openssl ncurses-libs
ENV MIX_ENV=prod
WORKDIR /app/examples/counter
RUN mix local.hex --force && mix local.rebar --force

COPY framework/mix.exs /app/framework/
COPY framework/lib /app/framework/lib
COPY examples/counter/mix.exs examples/counter/mix.lock ./
RUN mix deps.get --only prod && mix deps.compile

COPY examples/shared/static /app/examples/shared/static
COPY examples/counter/src ./src
COPY examples/counter/priv ./priv
RUN mix nex.build

EXPOSE 4000
CMD ["mix", "nex.start", "--host", "0.0.0.0", "--port", "4000"]
