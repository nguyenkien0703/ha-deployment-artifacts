# Etcd Cluster (DCS)

Cụm **etcd** 3 node dùng làm Distributed Configuration Store cho Patroni (hoặc làm KV
store chung). Etcd dùng **Raft** — cần số node lẻ; quorum = ⌊N/2⌋ + 1.

| Số node | Chịu lỗi |
|---------|----------|
| 3       | 1 node   |
| 5       | 2 node   |

## Docker Compose (dev/test)

```bash
cd docker-compose
docker compose up -d
docker compose exec etcd-1 etcdctl --endpoints=http://etcd-1:2379 endpoint status --write-out=table
docker compose exec etcd-1 etcdctl --endpoints=http://etcd-1:2379 member list
```

## Kubernetes

```bash
kubectl apply -f k8s/
# Kiểm tra:
kubectl exec etcd-0 -- etcdctl endpoint health --cluster
```

`statefulset.yaml` tạo 3 pod (`etcd-0/1/2`) với headless service `etcd` để bootstrap
qua initial-cluster tĩnh.

## Cần đổi trước production

- Bật **TLS** cho client + peer (hiện đang http cho dev).
- Bật **auth** (RBAC của etcd) nếu nhiều client dùng chung.
- Lên lịch **snapshot** định kỳ (`etcdctl snapshot save`) — etcd HA không thay thế backup.
- Đặt `--quota-backend-bytes` và nén (compaction) định kỳ để tránh phình DB.
