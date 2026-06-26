# Consul Cluster (DCS / Service Discovery)

Cụm **Consul** 3 server node — dùng thay thế etcd làm DCS cho Patroni, hoặc làm service
discovery / health checking / KV store. Consul server cũng dùng **Raft** (số node lẻ).

| Số server | Chịu lỗi |
|-----------|----------|
| 3         | 1 node   |
| 5         | 2 node   |

> Chọn **etcd HOẶC consul** làm DCS cho Patroni, không cần cả hai. Consul tiện hơn nếu
> bạn cũng cần service discovery / mesh; etcd nhẹ và sát với hệ sinh thái k8s hơn.

## Docker Compose (dev/test)

```bash
cd docker-compose
docker compose up -d
docker compose exec consul-1 consul members
# UI: http://localhost:8500
```

## Kubernetes

Khuyến nghị dùng **Helm chart chính thức** của HashiCorp cho production:

```bash
helm repo add hashicorp https://helm.releases.hashicorp.com
helm install consul hashicorp/consul -f k8s/helm-values.yaml --namespace consul --create-namespace
```

`k8s/helm-values.yaml` cấu hình 3 server, anti-affinity, bật UI.

## Dùng Consul làm DCS cho Patroni

Trong `patroni.yml`, thay khối `etcd3:` bằng:

```yaml
consul:
  host: consul:8500
  register_service: true
```

## Cần đổi trước production

- Bật **gossip encryption** (`consul keygen`) và **TLS** cho RPC/HTTP.
- Bật **ACL** (`acl.enabled = true`, default deny).
- Đặt `bootstrap_expect` đúng số server.
- Snapshot định kỳ: `consul snapshot save`.
