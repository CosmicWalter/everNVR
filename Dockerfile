FROM rust:1.93-trixie AS recorder
RUN apt-get update && apt-get install -y --no-install-recommends clang && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY packaging/moonfire/*.patch /tmp/
RUN git clone --depth 1 --branch v0.7.33 https://github.com/scottlamb/moonfire-nvr.git . \
    && test "$(git rev-parse HEAD)" = 5e064ceb55875b3d92aaa09928e223eb0c1591c5 \
    && git apply --unidiff-zero /tmp/recording-dir.patch \
    && git apply /tmp/flush-on-shutdown.patch
WORKDIR /src/server
RUN cargo build --release --locked --bin moonfire-nvr --features rusqlite/bundled

FROM golang:1.25-trixie AS app
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY *.go ./
COPY web ./web
RUN CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags="-s -w" -o /out/evernvr .

FROM debian:trixie-slim
LABEL org.opencontainers.image.source="https://github.com/CosmicWalter/everNVR"
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates sqlite3 tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && install -d -m 0700 -o 10001 -g 10001 /data
COPY --from=recorder /src/server/target/release/moonfire-nvr /usr/local/bin/
COPY --from=recorder /src/LICENSE.txt /usr/share/doc/evernvr/LICENSE-Moonfire.txt
COPY --from=app /out/evernvr /usr/local/bin/
COPY LICENSE /usr/share/doc/evernvr/LICENSE-everNVR.txt
USER 10001:10001
EXPOSE 8787
ENTRYPOINT ["evernvr"]
CMD ["host", "-data", "/data", "-listen", "0.0.0.0", "-nas"]
