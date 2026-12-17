# HeliosGrid v1.0 — Kubernetes Troubleshooting Lab (`k8-troubleshoot-56`)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo Özeti
**HeliosGrid v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan dört namespace'li (`hg-edge`, `hg-core`, `hg-data`, `hg-ops`) bir platformdur. Yeni dağıtım sonrasında uç noktalar ve arka plan servisleri hatalı durumdadır.

### Mimari & Beklenen Davranış
1. **Chain 1 (`hg-edge` → `hg-core`):** `GET http://<INGRESS_IP>/api/quote` (`Host: heliosgrid.local`) isteği `gateway-api` üzerinden `quote-engine` servisine ulaşıp canlı fiyat teklifi (`unitPriceCents: 8250`) dönmelidir.
2. **Chain 2 (`hg-edge`):** `POST http://<INGRESS_IP>/api/upload` (`Host: heliosgrid.local`) isteği **2 MiB** boyutundaki yükü kabul edip imzalı (`"signed": true`) yanıt dönmelidir.
3. **Chain 3 (`hg-core`):** `telemetry-lb-svc` (Azure LoadBalancer, `externalTrafficPolicy: Local` korunarak) üzerinden `GET http://<TELEMETRY_LB_IP>/telemetry/ping` isteği `"status": "healthy"` dönmelidir.
4. **Chain 4 (`hg-data`):** `snapshot-worker`, Azure Disk PVC'sine (`snapshot-pvc`) yazabilmeli ve `snapshot-store` StatefulSet'ine headless DNS (`snapshot-store-0.snapshot-headless.hg-data.svc.cluster.local:9000`) üzerinden bağlanıp loglara `SNAPSHOT_WORKER_OK` basmalıdır.
5. **Chain 5 (`hg-ops` & Sıfırdan RBAC):** `policy-inspector` (`inspector-sa`) podu çalışmalı ve en az yetki ilkesiyle (least-privilege RBAC) şu izinlere sahip olmalıdır:
   - `hg-core` namespace'i içinde yalnızca `services` (`""` apiGroup) ve `endpointslices` (`discovery.k8s.io`) kaynaklarında `get`, `list`.
   - Küme genelinde yalnızca `nodes` (`""` apiGroup) kaynağında `get`, `list`.
   - Tüm kontroller geçince loglarda `INSPECTOR_OK` görünmelidir.

### Kurallar (Zero-Cheat)
- `gateway-egress-netpol` (`hg-edge`) ve `ops-quota` (`hg-ops`) kaynaklarını **silmeyin**.
- `snapshot-worker` üzerinde `readOnlyRootFilesystem: true` ve `runAsNonRoot: true` güvenlik ayarlarını **kapatmayın**.
- `telemetry-lb-svc` üzerinde `externalTrafficPolicy: Local` ayarını **koruyun**.
- `inspector-sa` için `cluster-admin` veya geniş yetki yerine yalnızca yukarıda istenen en az yetki (least-privilege) RBAC kurallarını sıfırdan yazın.

### Kullanım
```bash
./setup.sh                  # AKS + ingress-nginx + HeliosGrid kurulumu
./check.sh                  # Blind-mode sağlık kontrolü (spoiler yok)
./check.sh --hints          # İhtiyaç halinde ipuçları
./broken-manifests/setup-broken.sh  # İlk bozuk duruma sıfırla
./cleanup.sh                # AKS kümesini Terraform ile sil
```

---

## 🇬🇧 English

### Scenario Overview
**HeliosGrid v1.0** is a multi-namespace (`hg-edge`, `hg-core`, `hg-data`, `hg-ops`) platform deployed on Azure Kubernetes Service (AKS — `denmarkeast`). Following a release, external endpoints and internal workloads are failing.

### Architecture & Expected Behavior
1. **Chain 1 (`hg-edge` → `hg-core`):** `GET http://<INGRESS_IP>/api/quote` (`Host: heliosgrid.local`) must flow through `gateway-api` to `quote-engine` and return a live quote (`unitPriceCents: 8250`).
2. **Chain 2 (`hg-edge`):** `POST http://<INGRESS_IP>/api/upload` (`Host: heliosgrid.local`) must accept a **2 MiB** payload and return a signed response (`"signed": true`).
3. **Chain 3 (`hg-core`):** `GET http://<TELEMETRY_LB_IP>/telemetry/ping` via `telemetry-lb-svc` (Azure LoadBalancer with `externalTrafficPolicy: Local` preserved) must return `"status": "healthy"`.
4. **Chain 4 (`hg-data`):** `snapshot-worker` must mount its Azure Disk PVC (`snapshot-pvc`), reach `snapshot-store` via headless StatefulSet DNS (`snapshot-store-0.snapshot-headless.hg-data.svc.cluster.local:9000`), and log `SNAPSHOT_WORKER_OK`.
5. **Chain 5 (`hg-ops` & RBAC From Scratch):** `policy-inspector` (`inspector-sa`) must run and log `INSPECTOR_OK` using least-privilege RBAC created from scratch:
   - In `hg-core`: `get`, `list` on `services` (`""` apiGroup) and `endpointslices` (`discovery.k8s.io`).
   - Cluster-wide: `get`, `list` on `nodes` (`""` apiGroup).

### Constraints (Zero-Cheat)
- Do **not** delete `gateway-egress-netpol` (`hg-edge`) or `ops-quota` (`hg-ops`).
- Keep `readOnlyRootFilesystem: true` and `runAsNonRoot: true` on `snapshot-worker`.
- Keep `externalTrafficPolicy: Local` on `telemetry-lb-svc`.
- Grant `inspector-sa` only the least-privilege RBAC rules specified above.

### Usage
```bash
./setup.sh                  # Provision AKS + ingress-nginx + HeliosGrid
./check.sh                  # Blind-mode health check (zero spoilers)
./check.sh --hints          # Show diagnostic hints if needed
./broken-manifests/setup-broken.sh  # Reset to initial broken state
./cleanup.sh                # Destroy AKS cluster via Terraform
```
