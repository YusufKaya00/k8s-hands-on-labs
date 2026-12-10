# k8-troubleshoot-52 — VectorMesh v1.0 (AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**VectorMesh v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan çoklu namespace'li bir mikroservis ve altyapı izleme platformudur. Son dağıtımın ardından harici trafik akışları, servisler arası yönlendirmeler, node ajanları ve periyodik snapshot görevleri beklenen şekilde çalışmamaktadır.

### Mimari ve Trafik Akışı
```text
Client (Host: vectormesh.local)
  │
  ├──► [ingress-nginx] ──► Ingress (catalog-ingress) ──► catalog-svc ──► catalog-api (vm-edge)
  │                                                                         │
  │                                                                         ▼ (ExternalName DNS)
  │                                                                  inventory-alias (vm-edge)
  │                                                                         │
  │                                                                         ▼ (NetPol)
  │                                                                  inventory-svc ──► inventory-api (vm-mesh)
  │
  └──► [ingress-nginx] ──► Ingress (query-ingress) ────► query-svc ───► query-api (vm-edge, InitContainer + Egress NetPol)
                                                                            │
                                                                            ▼ (Headless DNS)
                                                                  shard-0.shard-headless ──► shard StatefulSet (vm-data)

Client (Direct LB IP)
  └──► [Azure LoadBalancer] ──► edge-lb-svc (externalTrafficPolicy: Local) ──► edge-lb (vm-edge)

Ops (vm-ops)
  ├──► node-inspector (DaemonSet — tüm node'larda readOnlyRootFilesystem: true ile çalışmalı)
  └──► mesh-snapshotter (CronJob — snapshotter-sa ile periyodik envanter alır)
```

### Hedefler & Beklenen Davranış
1. **Zincir 1 (`catalog-api` → `inventory-api`):** `GET http://<INGRESS_IP>/catalog/items` (`Host: vectormesh.local`) isteği `200 OK` ve envanter listesini (`router-x1`) döndürmelidir.
2. **Zincir 2 (`query-api` → `shard` StatefulSet):** `GET http://<INGRESS_IP>/query/state` (`Host: vectormesh.local`) isteği `200 OK` ve `shard-0` durumunu (`synced`) döndürmelidir.
3. **Zincir 3 (`edge-lb` LoadBalancer):** `GET http://<EDGE_LB_IP>/edge/ping` isteği `200 OK` ve `pong` döndürmelidir (`externalTrafficPolicy: Local` korunmalıdır).
4. **Zincir 4 (`node-inspector` DaemonSet):** `vm-ops` içindeki `node-inspector` DaemonSet'i kümedeki tüm node'larda `Ready` olmalıdır (`readOnlyRootFilesystem: true` korunmalıdır).
5. **Zincir 5 (`mesh-snapshotter` CronJob & RBAC):** `vm-ops` içindeki `mesh-snapshotter` CronJob'ı aktif olarak çalışmalı ve en az bir Job'ı başarıyla (`Succeeded`) tamamlamalıdır.
   - **RBAC Gereksinimi (sıfırdan yazılacak):** `vm-ops` namespace'indeki `snapshotter-sa` ServiceAccount'u için:
     - `vm-mesh` namespace'inde `pods` ve `services` kaynakları üzerinde `get`, `list` yetkisi,
     - Küme genelinde `nodes` kaynağı üzerinde `get`, `list` yetkisi tanımlanmalıdır.

### Kurallar
- `NetworkPolicy` objelerini silmeyin; doğru kuralı yazın.
- `readOnlyRootFilesystem: true` ve `externalTrafficPolicy: Local` güvenlik/ağ politikalarını kaldırmayın.

### Kullanım
```bash
./setup.sh                  # AKS + ingress-nginx + VectorMesh kurulumu
./check.sh                  # Durumu kontrol et (spoiler yok)
./check.sh --hints          # İpucu gerekirse
./broken-manifests/setup-broken.sh   # Başlangıç bozuk durumuna sıfırla
./cleanup.sh                # AKS kümesini temizle
```

---

## 🇬🇧 English

### Scenario
**VectorMesh v1.0** is a multi-namespace microservices and infrastructure monitoring platform running on Azure Kubernetes Service (AKS — `denmarkeast`). After the latest rollout, external traffic flows, cross-namespace service routing, node-level agents, and scheduled snapshot jobs are failing.

### Targets & Expected Behavior
1. **Chain 1 (`catalog-api` → `inventory-api`):** `GET http://<INGRESS_IP>/catalog/items` (`Host: vectormesh.local`) must return `200 OK` with inventory items (`router-x1`).
2. **Chain 2 (`query-api` → `shard` StatefulSet):** `GET http://<INGRESS_IP>/query/state` (`Host: vectormesh.local`) must return `200 OK` with `shard-0` (`synced`).
3. **Chain 3 (`edge-lb` LoadBalancer):** `GET http://<EDGE_LB_IP>/edge/ping` must return `200 OK` with `pong` (`externalTrafficPolicy: Local` must remain enforced).
4. **Chain 4 (`node-inspector` DaemonSet):** `node-inspector` in `vm-ops` must be `Ready` on every node in the cluster (`readOnlyRootFilesystem: true` must remain enforced).
5. **Chain 5 (`mesh-snapshotter` CronJob & RBAC):** `mesh-snapshotter` in `vm-ops` must be active and complete a Job successfully.
   - **RBAC Requirement (write from scratch):** Grant `snapshotter-sa` (in `vm-ops`):
     - `get`, `list` on `pods` and `services` in `vm-mesh`,
     - `get`, `list` on `nodes` cluster-wide.

### Usage
```bash
./setup.sh                  # Provision AKS + ingress-nginx + VectorMesh
./check.sh                  # Verify platform health (blind mode)
./check.sh --hints          # Show hints if needed
./broken-manifests/setup-broken.sh   # Reset to initial broken state
./cleanup.sh                # Destroy AKS cluster
```
