# HAProxy + Keepalived (LB + VIP failover)

Tầng load balancer HA đặt trước Postgres/Redis. **HAProxy** phân phối kết nối; **Keepalived**
giữ một **Virtual IP (VIP)** nổi giữa 2+ node HAProxy theo giao thức VRRP, loại bỏ SPOF ở
tầng LB.

```
        client ──► VIP (vd 192.168.1.100)
                    │  (Keepalived VRRP: MASTER giữ VIP, BACKUP chờ)
            ┌───────┴────────┐
       lb-1 (HAProxy)   lb-2 (HAProxy)
            └───────┬────────┘
        ┌───────────┼────────────┐
   patroni-1   patroni-2   patroni-3   (route theo Patroni REST health check)
```

## Mô hình hoạt động

- **Keepalived**: lb-1 là `MASTER` (priority cao), giữ VIP. Nếu HAProxy/lb-1 chết,
  `vrrp_script chk_haproxy` fail → priority giảm → lb-2 (`BACKUP`) chiếm VIP.
- **HAProxy**: với Postgres, dùng `httpchk` tới Patroni REST (`:8008/master`, `/replica`)
  nên luôn route đúng primary/replica kể cả sau failover. Với Redis, check role qua
  Sentinel hoặc TCP.

## Triển khai trên VM (khuyến nghị cho Keepalived)

> Keepalived dùng VRRP (multicast/L2) nên hợp với **VM/bare-metal** hơn k8s. Trên k8s,
> thay vai trò VIP bằng `Service type=LoadBalancer` hoặc **MetalLB**.

1. Cài trên mỗi LB node: `apt-get install -y haproxy keepalived`
2. Copy `haproxy.cfg` → `/etc/haproxy/haproxy.cfg` (giống nhau trên cả 2 node).
3. Copy script health check → `/etc/keepalived/chk_haproxy.sh` (chmod +x).
4. Copy keepalived config:
   - lb-1: `keepalived-master.conf` → `/etc/keepalived/keepalived.conf`
   - lb-2: `keepalived-backup.conf` → `/etc/keepalived/keepalived.conf`
5. Sửa `interface`, `virtual_ipaddress`, `auth_pass`, danh sách backend cho đúng môi trường.
6. `systemctl enable --now haproxy keepalived`
7. Kiểm tra VIP: `ip addr show <interface>` trên lb-1 phải thấy VIP.

## Test failover

```bash
# Trên lb-1 (đang MASTER):
systemctl stop haproxy
# VIP phải nhảy sang lb-2 trong ~vrrp interval. Kiểm tra:
ip addr show     # trên lb-2 giờ có VIP
```

## Docker Compose (chỉ minh hoạ HAProxy)

`docker-compose/` chạy 2 HAProxy cho dev. Keepalived/VRRP **không** chạy tốt trong bridge
network mặc định của Docker — dùng VM cho phần VIP thật.

## Cần đổi trước production

- `auth_pass` của VRRP (đang placeholder).
- `virtual_router_id` phải **duy nhất** trong cùng L2 broadcast domain.
- Danh sách backend server (IP các node Patroni/Redis).
- Bật `stats` HAProxy có auth, hoặc giới hạn truy cập.
