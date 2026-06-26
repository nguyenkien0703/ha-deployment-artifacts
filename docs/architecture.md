# Kiến trúc & nguyên tắc HA

Tài liệu tổng hợp các quyết định thiết kế chung cho các stack trong repo này.

## 1. Tầng và vai trò

| Tầng | Thành phần | Cơ chế HA | SPOF được loại bỏ |
|------|------------|-----------|-------------------|
| LB / VIP | HAProxy + Keepalived | VRRP active/standby | Mất 1 LB node |
| Cache | Redis + Sentinel | Quorum failover | Mất Redis master |
| RDBMS | Patroni + Postgres | Leader election qua DCS | Mất Postgres primary |
| DCS | Etcd / Consul | Raft consensus | Mất 1 (cụm 3) hoặc 2 (cụm 5) node |

## 2. Nguyên tắc quorum

Mọi thành phần đồng thuận (Sentinel, etcd, consul) cần **số node lẻ** để tránh split-brain:

- 3 node → chịu lỗi 1, vẫn có majority (2/3).
- 5 node → chịu lỗi 2 (3/5).
- **Không** dùng số chẵn: 4 node vẫn chỉ chịu lỗi 1 nhưng tốn thêm tài nguyên và tăng rủi ro tie.

## 3. Phân tán vật lý (anti-affinity)

- Pod/VM của cùng cluster phải nằm trên **node vật lý / availability zone khác nhau**.
- K8s: `podAntiAffinity` (xem các StatefulSet). VM: phân bổ qua rack/hypervisor khác nhau.
- DCS trải đều 3 zone để mất 1 zone vẫn còn quorum.

## 4. Luồng failover Postgres (Patroni)

```
1. Primary chết
2. Leader key trong DCS hết TTL (mặc định 30s)
3. Các replica tranh leader key; node ít lag nhất thắng
4. Node thắng promote thành primary (pg_promote)
5. Patroni gắn label/cập nhật endpoint → HAProxy health check /master đổi target
6. Các replica còn lại re-point streaming về primary mới (pg_rewind nếu cần)
```

Tham số đánh đổi:
- `ttl` thấp → phát hiện nhanh nhưng nhạy với network blip.
- `synchronous_mode: true` → zero data loss, tăng latency ghi.
- `maximum_lag_on_failover` → chặn promote replica lag quá nhiều (mất data).

## 5. Luồng failover Redis (Sentinel)

```
1. Master không phản hồi > down-after-milliseconds (5s)
2. Mỗi Sentinel đánh dấu SDOWN (subjective down)
3. Đạt quorum (2/3) → ODOWN (objective down)
4. Sentinel bầu leader, chọn replica tốt nhất (priority, offset, runid)
5. SLAVEOF NO ONE trên replica được chọn → master mới
6. Reconfigure các replica + thông báo client qua pub/sub
```

## 6. HA không thay thế backup

| Vấn đề | HA giải quyết? | Cần thêm |
|--------|----------------|----------|
| Node/process chết | ✅ | — |
| Lỗi phần cứng đơn lẻ | ✅ | — |
| Xoá nhầm bảng / data corruption | ❌ | Backup + PITR (pgBackRest, WAL archive) |
| Lỗi logic lan ra mọi replica | ❌ | Backup giữ nhiều thời điểm |
| Mất toàn bộ cluster/zone | ⚠️ một phần | Backup off-site + DR plan |

→ Luôn cấu hình backup độc lập: Postgres (pgBackRest/WAL), Redis (RDB+AOF off-host),
etcd/consul (snapshot định kỳ).

## 7. Checklist trước production

- [ ] Thay toàn bộ placeholder mật khẩu (`ChangeMe_*`).
- [ ] Bật TLS: client–server và peer–peer cho DCS, Postgres SSL, Redis TLS.
- [ ] Bật auth/ACL trên etcd/consul.
- [ ] Đặt storage class + IOPS phù hợp; test khôi phục từ snapshot.
- [ ] Cấu hình monitoring + alerting (xem mục dưới).
- [ ] Diễn tập failover thực tế (game day) định kỳ.
- [ ] Tài liệu runbook: ai làm gì khi sự cố.

## 8. Monitoring đề xuất

| Thành phần | Exporter | Metric quan trọng |
|------------|----------|-------------------|
| Redis | redis_exporter | `redis_up`, role, replication lag |
| Postgres | postgres_exporter + Patroni `/metrics` | leader, replication lag, connections |
| Etcd | etcd `/metrics` | leader changes, raft proposals failed, db size |
| HAProxy | haproxy_exporter | backend up/down, sessions, response time |
