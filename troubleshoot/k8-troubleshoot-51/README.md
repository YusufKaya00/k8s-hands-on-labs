# k8-troubleshoot-51 — PulseGrid v1.0 (AKS)

## 🇹🇷 Türkçe

### Senaryo
**PulseGrid v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan enerji şebekesi telemetri, alarm ve denetim platformudur. Dağıtım sonrası tüm servis zincirleri arızalı durumdadır.

```text
[Client]
   │
   ├─► [Azure LB: ingress-nginx] ─► [Ingress (Host: pulsegrid.local)]
   │        ├─► /ingest        ─► [ingest-svc]  ─► [ingest-api (pg-ingress)]
   │        └─► /api/telemetry ─► [gateway-svc] ─► [gateway-api (pg-ingress)]
   │                                                   │ (Cross-NS + NetPol + DNS)
   │                                                   ▼
   │                                            [telemetry-svc (pg-core)]
   │
   ├─► [Azure LB: alert-relay-lb] ────────────────► [alert-relay (pg-core)]
   │
   ├─► [archive-writer (pg-data)] ────────────────► [PVC: archive-pvc (Azure Disk)]
   │
   └─► [cluster-auditor (pg-audit)] ──────────────► [Kubernetes API]
```

### Görevler
1. **Chain 1 (`ingest-api` — `pg-ingress`):** `http://<INGRESS_IP>/ingest` (`Host: pulsegrid.local`) isteği `200 OK` dönmelidir.
2. **Chain 2 (`gateway-api` → `telemetry-svc` — `pg-ingress` → `pg-core`):** `http://<INGRESS_IP>/api/telemetry` (`Host: pulsegrid.local`) isteği `telemetry-svc` verisini uçtan uca dönmelidir. `gateway-egress-netpol` silinmemelidir.
3. **Chain 3 (`archive-writer` — `pg-data`):** `archive-writer` pod'u çalışmalı ve `/data/archive.log` dosyasına düzenli kayıt yazmalıdır. `data-quota` (`ResourceQuota`) ve `runAsNonRoot: true` korunmalıdır.
4. **Chain 4 (`alert-relay` — `pg-core`):** `alert-relay-lb` (`LoadBalancer`) dış IP'si üzerinden `200 OK` (`mode: active`) dönmelidir.
5. **Chain 5 — Sıfırdan RBAC Görevi (`cluster-auditor` — `pg-audit`):**
   - Bu görev için hazır bir `Role`/`ClusterRole` manifesti **verilmemiştir**; gerekli RBAC objelerini sıfırdan oluşturmanız gerekir.
   - `pg-audit` namespace'indeki `auditor-sa` ServiceAccount'u:
     - Yalnızca **`pg-core`** namespace'indeki `pods` ve `services` kaynaklarını `get` ve `list` edebilmelidir.
     - Cluster genelindeki **`nodes`** kaynaklarını `get` ve `list` edebilmelidir.
     - **Least-privilege kuralı:** `cluster-admin`, wildcard (`*`) veya `delete` gibi gereksiz yetkiler verilmemelidir; `pg-data` gibi diğer namespace'lere erişimi olmamalıdır.

### Kullanım
```bash
# 1. AKS + ingress-nginx + PulseGrid kurulumu
./setup.sh
# (Cluster zaten hazırsa: ./setup.sh --skip-terraform)

# 2. Sağlık kontrolü (blind mode — spoiler içermez)
./check.sh

# 3. İpuçları (gerekirse)
./check.sh --hints

# 4. Labı başlangıçtaki bozuk haline sıfırlama
./broken-manifests/setup-broken.sh

# 5. Temizlik (AKS kaynaklarını siler)
./cleanup.sh
```

---

## 🇬🇧 English

### Scenario
**PulseGrid v1.0** is an energy grid telemetry, alerting, and auditing platform deployed on Azure Kubernetes Service (AKS — `denmarkeast`). After deployment, all five service chains are degraded or failing.

### Objectives
1. **Chain 1 (`ingest-api` — `pg-ingress`):** `http://<INGRESS_IP>/ingest` (`Host: pulsegrid.local`) must return `200 OK`.
2. **Chain 2 (`gateway-api` → `telemetry-svc` — `pg-ingress` → `pg-core`):** `http://<INGRESS_IP>/api/telemetry` (`Host: pulsegrid.local`) must return upstream telemetry data end-to-end while keeping `gateway-egress-netpol` enforced.
3. **Chain 3 (`archive-writer` — `pg-data`):** `archive-writer` must run and write `archive-ok` entries to `/data/archive.log` while preserving `data-quota` (`ResourceQuota`) and `runAsNonRoot: true`.
4. **Chain 4 (`alert-relay` — `pg-core`):** `alert-relay-lb` (`LoadBalancer`) must serve `200 OK` (`mode: active`) on its external IP.
5. **Chain 5 — Author RBAC From Scratch (`cluster-auditor` — `pg-audit`):**
   - No pre-existing `Role`/`ClusterRole` manifests are provided; create the required RBAC objects from scratch.
   - ServiceAccount `auditor-sa` in `pg-audit` must:
     - Only `get` and `list` `pods` and `services` in namespace **`pg-core`**.
     - `get` and `list` cluster-scoped **`nodes`**.
     - **Least-privilege:** Do not grant `cluster-admin`, wildcard (`*`), `delete`, or access to other namespaces such as `pg-data`.

### Usage
```bash
./setup.sh                  # Provision AKS + ingress-nginx + PulseGrid
./setup.sh --skip-terraform # Deploy/reset Helm release on an existing cluster
./check.sh                  # Blind-mode verification
./check.sh --hints          # Verification with hints
./broken-manifests/setup-broken.sh # Reset to initial broken state
./cleanup.sh                # Destroy AKS cluster & resource group
```
