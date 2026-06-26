# Redis Sentinel HA

Triển khai Redis ở chế độ **1 master + N replica**, với cụm **Sentinel** giám sát và tự
động failover khi master chết.

## Cách hoạt động

- Sentinel theo dõi master & replica, dùng **quorum** để quyết định master "khách quan
  down" (ODOWN) rồi bầu một replica lên làm master mới.
- Cần **số Sentinel lẻ ≥ 3** để có quorum chịu lỗi. Quorum mẫu ở đây = 2.
- Client kết nối qua Sentinel (`SENTINEL get-master-addr-by-name`) hoặc qua HAProxy
  (xem [`../haproxy-keepalived`](../haproxy-keepalived)).

## Docker Compose (dev/test)

```bash
cd docker-compose
docker compose up -d
# Kiểm tra master hiện tại:
docker compose exec sentinel-1 redis-cli -p 26379 sentinel get-master-addr-by-name mymaster
# Thử failover: dừng master
docker compose stop redis-master
# Sau ~5-10s, một replica sẽ được promote. Kiểm tra lại lệnh trên.
```

Stack gồm: `redis-master`, `redis-replica-1`, `redis-replica-2`, `sentinel-1/2/3`.

## Kubernetes

```bash
kubectl apply -f k8s/
```

- `redis-statefulset.yaml`: 3 replica Redis (ordinal 0 khởi đầu là master).
- `sentinel-statefulset.yaml`: 3 Sentinel.
- `configmap.yaml`: redis.conf + sentinel.conf + init script chọn master.
- `service.yaml`: headless service cho stable DNS + service cho Sentinel.

> Lưu ý: manifest k8s dùng init logic đơn giản (pod-0 là master ban đầu). Với production
> nên cân nhắc **Bitnami Redis Helm chart** hoặc **Redis Operator** để xử lý reconfig
> động khi master đổi.

## Cần đổi trước production

- `requirepass` / `masterauth` (đang để placeholder `ChangeMe_RedisPass`).
- `down-after-milliseconds`, `failover-timeout` theo SLA.
- Resource requests/limits và `maxmemory` policy.
- Bật persistence phù hợp (RDB + AOF).
