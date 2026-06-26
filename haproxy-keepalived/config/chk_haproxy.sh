#!/bin/sh
# Health check cho Keepalived: trả về 0 nếu HAProxy đang chạy, khác 0 nếu chết.
# Khi script fail, Keepalived giảm priority để node khác chiếm VIP.
if pidof haproxy >/dev/null 2>&1; then
    exit 0
else
    exit 1
fi
