# syntax=docker/dockerfile:1
FROM golang:1.26-alpine AS build

WORKDIR /src
COPY go.mod ./
COPY . .

# VERSION 必须能在构建时覆盖：控制台的「检查更新」要拿它跟 GitHub release 比，
# 而 "docker" 解析不出 semver（parseSemver 失败 → 永远不提示新版本）。
#   docker compose build --build-arg VERSION=$(git describe --tags)
# 不传时保持 "docker"：明确表示「这个二进制不是按 tag 构建的」。
ARG VERSION=docker
RUN CGO_ENABLED=0 go build -trimpath \
    -ldflags "-s -w -X main.version=${VERSION}" \
    -o /out/deepaicode2api .

# xray 出口客户端：把 EGRESS_VLESS 指向的节点转成本机 socks5，
# 供网关经 PROXY_POOL 走住宅出口（机房 IP 已被上游按 VPN 拒绝）。
FROM alpine:3.20 AS xray
RUN apk add --no-cache curl unzip ca-certificates \
 && curl -fsSL -o /tmp/xray.zip https://github.com/XTLS/Xray-core/releases/download/v26.11.9/Xray-linux-64.zip \
 && echo "b651f7e1d9966ee2c1b1ee1bf8b52c72771824d3065dce96bbc8bcc19ed95f82  /tmp/xray.zip" | sha256sum -c - \
 && unzip -o /tmp/xray.zip -d /tmp/xray xray \
 && chmod +x /tmp/xray/xray

FROM alpine:3.20

# hadolint ignore=DL3018
RUN apk add --no-cache ca-certificates tzdata python3 \
 && adduser -D -u 10001 app \
 && mkdir -p /data \
 && chown 10001:10001 /data

COPY --from=build /out/deepaicode2api /usr/local/bin/deepaicode2api
COPY --from=xray /tmp/xray/xray /usr/local/bin/xray
COPY entrypoint.sh /app/entrypoint.sh
COPY parse_egress.py /app/parse_egress.py
RUN chmod +x /app/entrypoint.sh

WORKDIR /app
USER 10001:10001

ENV DEEPAI2API_HOST=0.0.0.0 \
    DEEPAI2API_PORT=10087 \
    DEEPAI2API_DATA_PATH=/data/deepaicode2api-data.json

VOLUME ["/data"]
EXPOSE 10087

ENTRYPOINT ["/app/entrypoint.sh"]
