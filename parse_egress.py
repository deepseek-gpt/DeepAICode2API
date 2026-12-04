#!/usr/bin/env python3
"""把 EGRESS_VLESS（一条 vless:// 分享链接）转成 xray 客户端配置。

只支持部署里用到的形态：VLESS + WebSocket + TLS。生成的配置在本机
127.0.0.1:11080 开一个 socks5 入口，出站走链接指向的节点；网关再用
PROXY_POOL=socks5://127.0.0.1:11080 把上游流量交给它。

拨号地址不用链接里的 add（常是 cf.* 优选域名，在部分网络下打不开），
改拨 host 参数（回落到 sni）：那是隧道真正的域名，实测可达。
"""
import json
import os
import sys
from urllib.parse import urlparse, parse_qs, unquote


def main() -> int:
    link = os.environ.get("EGRESS_VLESS", "").strip()
    if not link:
        return 0  # 没配出口就什么都不生成，入口脚本据此跳过 xray
    u = urlparse(link)
    if u.scheme != "vless" or not u.username or not u.hostname:
        print("EGRESS_VLESS 不是合法的 vless 链接", file=sys.stderr)
        return 1
    q = {k: v[0] for k, v in parse_qs(u.query).items()}
    if q.get("type", "ws") != "ws" or q.get("security", "") != "tls":
        print("只支持 type=ws + security=tls 的 vless 链接", file=sys.stderr)
        return 1
    dial_host = q.get("host") or q.get("sni") or u.hostname
    cfg = {
        "log": {"loglevel": "warning"},
        "inbounds": [{
            "listen": "127.0.0.1",
            "port": 11080,
            "protocol": "socks",
            "settings": {"udp": True},
        }],
        "outbounds": [{
            "protocol": "vless",
            "settings": {"vnext": [{
                "address": dial_host,
                "port": u.port or 443,
                "users": [{
                    "id": unquote(u.username),
                    "encryption": q.get("encryption", "none"),
                }],
            }]},
            "streamSettings": {
                "network": "ws",
                "security": "tls",
                "tlsSettings": {
                    "serverName": q.get("sni") or dial_host,
                    "fingerprint": q.get("fp", "chrome"),
                },
                "wsSettings": {
                    "path": q.get("path", "/"),
                    "headers": {"Host": q.get("host") or dial_host},
                },
            },
        }],
    }
    out = sys.argv[1] if len(sys.argv) > 1 else "/tmp/xray-egress.json"
    with open(out, "w", encoding="utf-8") as f:
        json.dump(cfg, f)
    return 0


if __name__ == "__main__":
    sys.exit(main())
