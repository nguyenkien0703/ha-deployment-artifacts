# Postgres HA với Patroni

Triển khai PostgreSQL HA dùng **Patroni** để quản lý streaming replication và **bầu
leader** thông qua một Distributed Configuration Store (DCS — etcd hoặc consul).

## Cách hoạt động

- Mỗi node chạy Patroni + Postgres. Patroni ghi/giữ leader key trong DCS với TTL.
- Node giữ được leader key là **primary** (read-write); các node còn lại là **replica**
  (read-only, streaming replication từ primary).
- Khi primary chết, leader key hết TTL → Patroni tổ chức bầu lại → một replica đủ điều
  kiện (ít lag nhất) được promote.
- Truy cập qua HAProxy: dùng REST health check của Patroni (`:8008/master`, `:8008/replica`)
  để route đọc/ghi. Xem [`../haproxy-keepalived`](../haproxy-keepalived).

> Patroni cần một DCS. Stack compose dưới đây đã kèm sẵn etcd. Trên k8s xem
> [`../etcd`](../etcd) (hoặc dùng Kubernetes API làm DCS qua Zalando operator).

## Docker Compose (dev/test)

```bash
cd docker-compose
docker compose up -d
# Xem trạng thái cluster:
docker compose exec patroni-1 patronictl -c /etc/patroni/patroni.yml list
# Thử failover: dừng leader hiện tại rồi xem replica được promote
docker compose stop patroni-1
docker compose exec patroni-2 patronictl -c /etc/patroni/patroni.yml list
```

Stack gồm: `etcd`, `patroni-1/2/3` (mỗi node Postgres 16 + Patroni), `haproxy`.

- Kết nối ghi (primary): `psql -h localhost -p 5000 -U postgres`
- Kết nối đọc (replica):  `psql -h localhost -p 5001 -U postgres`

## Kubernetes

```bash
# Cần etcd trước (xem ../etcd) hoặc dùng Patroni với Kubernetes-native DCS.
kubectl apply -f k8s/
```

- `configmap.yaml`: template patroni.yml (render qua env trong entrypoint).
- `statefulset.yaml`: 3 node Patroni + Postgres.
- `service.yaml`: service `postgres-primary` (chọn pod có label `role=master` do Patroni
  gắn) và `postgres-replica`.

> Production khuyến nghị mạnh dùng **Zalando postgres-operator** hoặc **CloudNativePG**
> thay vì tự quản StatefulSet — chúng xử lý bootstrap, backup, switchover an toàn hơn.

## Cần đổi trước production

- Mật khẩu: `superuser`, `replication`, `rewind` (đang là placeholder).
- `pg_hba` rules (đang để rộng cho dev).
- Tham số Postgres: `max_connections`, `shared_buffers`, `wal_keep_size`…
- Bật backup: pgBackRest / WAL archiving tới object storage.
- `synchronous_mode: true` nếu yêu cầu zero data loss (đánh đổi latency).
