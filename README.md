# HA Deployment Artifacts

Kho lưu trữ các **artifact triển khai High Availability (HA)** cho các thành phần hạ tầng
phổ biến. Mỗi thành phần có sẵn config mẫu chạy được cho **Docker Compose** (dev/test)
và **Kubernetes** (production).

## Mục lục thành phần

| Thành phần | Vai trò | Cơ chế HA | Thư mục |
|------------|---------|-----------|---------|
| **Redis Sentinel** | Cache / in-memory store | Master-replica + Sentinel quorum failover | [`redis-sentinel/`](./redis-sentinel) |
| **Postgres Patroni** | RDBMS | Streaming replication + leader election (DCS) | [`postgres-patroni/`](./postgres-patroni) |
| **Etcd** | Distributed KV / DCS | Raft consensus cluster | [`etcd/`](./etcd) |
| **Consul** | Service discovery / DCS | Raft consensus cluster | [`consul/`](./consul) |
| **HAProxy + Keepalived** | L4/L7 load balancer + VIP | Active/standby VIP failover | [`haproxy-keepalived/`](./haproxy-keepalived) |

## Kiến trúc tổng thể

```
                 ┌──────────────────────────┐
   Client  ──►   │  VIP (Keepalived VRRP)    │
                 │  HAProxy (active/standby) │
                 └────────────┬─────────────┘
            ┌─────────────────┼──────────────────┐
            ▼                 ▼                  ▼
   ┌────────────────┐  ┌───────────────┐  ┌──────────────┐
   │ Redis Sentinel │  │ Patroni (PG)  │  │   App tier   │
   │ master+replica │  │ leader+replica│  │              │
   └────────────────┘  └───────┬───────┘  └──────────────┘
                               ▼
                    ┌─────────────────────┐
                    │  DCS: Etcd / Consul │
                    │   (Raft, 3/5 nodes) │
                    └─────────────────────┘
```

- **Etcd hoặc Consul** đóng vai trò Distributed Configuration Store (DCS) cho Patroni
  bầu leader. Chọn **một** trong hai.
- **HAProxy** route traffic tới Patroni leader (qua REST health check `/master`,
  `/replica`) và tới Redis master.
- **Keepalived** giữ một Virtual IP nổi giữa các node HAProxy để không có SPOF ở tầng LB.

## Quy ước

- Mỗi thư mục thành phần có `README.md` riêng mô tả cách chạy, số node tối thiểu, và
  các điểm cần đổi trước khi lên production (mật khẩu, storage class, resource limits…).
- `docker-compose/` dùng cho dev/test trên một máy. **Không** dùng cho production.
- `k8s/` chứa manifest thuần (StatefulSet/Service/ConfigMap). Có thể chuyển sang Helm/Kustomize sau.
- Tất cả mật khẩu/secret trong repo là **placeholder** — bắt buộc thay trước khi triển khai.

## Lưu ý production

1. **Quorum**: DCS (etcd/consul) cần số node lẻ ≥ 3 để chịu lỗi 1 node.
2. **Anti-affinity**: phân tán pod/VM qua các node/zone vật lý khác nhau.
3. **Storage**: dùng PersistentVolume với storage class có IOPS phù hợp cho Postgres.
4. **Backup**: HA ≠ backup. Cấu hình backup riêng (pgBackRest, RDB/AOF, etcd snapshot).
5. **Monitoring**: scrape metrics (redis_exporter, postgres_exporter, patroni, haproxy_exporter).
