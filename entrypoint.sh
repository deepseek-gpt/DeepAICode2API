#!/bin/sh
# 容器入口：可选先起一个 xray 出口客户端，再 exec 网关本体。
#
# EGRESS_VLESS 存在时，parse_egress.py 把它转成 xray 配置（本机
# 127.0.0.1:11080 的 socks5），xray 后台运行；网关经 PROXY_POOL
# =socks5://127.0.0.1:11080 从该节点出口访问上游。没配 EGRESS_VLESS
# 时行为与原来完全一致（直连）。
set -e

if [ -n "${EGRESS_VLESS:-}" ]; then
  if python3 /app/parse_egress.py /tmp/xray-egress.json; then
    /usr/local/bin/xray run -c /tmp/xray-egress.json &
  else
    echo "egress: EGRESS_VLESS 解析失败，回落直连" >&2
  fi
fi

exec /usr/local/bin/deepaicode2api "$@"
