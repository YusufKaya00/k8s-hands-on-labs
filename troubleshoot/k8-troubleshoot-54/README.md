# k8-troubleshoot-54 — KestrelOps v1.0 (AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Senaryo
**KestrelOps v1.0**, Azure Kubernetes Service (AKS — `denmarkeast`) üzerinde çalışan çoklu namespace'li bir dağıtım, raporlama, veri alımı (ingest), arşivleme ve küme denetim platformudur. Son sürüm geçişinin ardından harici Ingress uç noktaları, servisler arası veri akışları, harici LoadBalancer erişimi, batch arşiv işçisi ve RBAC denetleyicisi beklenildiği gibi çalışmamaktadır.

### Mimari ve Trafik Akışı
```text
Client (Host: kestrelops.local)
  │
  ├──► [ingress-nginx] ──► Ingress (dispatch-ingress) ──► dispatch-svc ──► dispatch-api (ko-edge, Egress NetPol)
  │                                                                          │
  │                                                                          ▼ (Cross-NS Headless DNS :8080)
  │                                                                   shard-headless ──► shard-store-0 (ko-data)
  │
  └──► [ingress-nginx] ──► Ingress (report-ingress)   ──► report-svc   ──► report-api (ko-edge, ConfigMap + Export)

Client (Direct LB IP)
  └──► [Azure LoadBalancer] ──► ingest-lb-svc ──► ingest-lb (ko-data)

Batch & Audit
  ├──► ko-batch: archive-worker (Dedicated Node pool=batch + Azure Disk PVC + Hardened SecurityContext)
  └──► ko-audit: rbac-scanner   (ResourceQuota + ServiceAccount scanner-sa + API Server denetimi)
```

### Hedefler & Beklenen Davranış
1. **Zincir 1 (`dispatch-api` → `shard-store`):** `GET http://<INGRESS_IP>/dispatch/snapshot` (`Host: kestrelops.local`) isteği `200 OK` ve `"shardEpoch": 42` içeren JSON döndürmelidir.
2. **Zincir 2 (`report-api`):** `GET http://<INGRESS_IP>/reports/export` (`Host: kestrelops.local`) isteği `200 OK` ve `"report": "ready"`, `"profile": "prod"` içeren JSON döndürmelidir.
3. **Zincir 3 (`ingest-lb` LoadBalancer):** `GET http://<INGEST_LB_IP>/ingest/ping` isteği harici istemciden `200 OK` ve `"status": "ready"` döndürmelidir.
4. **Zincir 4 (`archive-worker`):** `ko-batch` içindeki `archive-pvc` `Bound` olmalı ve `archive-worker` podu loglarında `ARCHIVE_OK` üretmelidir (`pool=batch:NoSchedule` node taint'i, `runAsNonRoot: true` ve `readOnlyRootFilesystem: true` korunmalıdır).
5. **Zincir 5 (`rbac-scanner` & Sıfırdan RBAC):** `ko-audit` içindeki `rbac-scanner` podu loglarında `SCANNER_OK` üretmelidir (`audit-quota` korunmalıdır).
   - **RBAC Gereksinimi (sıfırdan yazılacak):** `ko-audit` namespace'indeki `scanner-sa` ServiceAccount'u için en az yetki prensibiyle:
     - `ko-data` namespace'inde core (`""`) API grubundaki `services` ve `configmaps` kaynakları üzerinde `get`, `list` yetkisi,
     - Küme genelinde `storage.k8s.io` API grubundaki `storageclasses` kaynağı üzerinde `get`, `list` yetkisi tanımlanmalıdır.

### Kurallar
- `dispatch-egress-netpol` (`NetworkPolicy`) ve `audit-quota` (`ResourceQuota`) objelerini silmeyin; kuralları/kaynak limitlerini doğru yapılandırın.
- Node üzerindeki `pool=batch:NoSchedule` taint'ini kaldırmayın.
- `archive-worker` üzerindeki `runAsNonRoot: true` ve `readOnlyRootFilesystem: true` güvenlik ayarlarını kaldırmayın.

### Kullanım
```bash
./setup.sh                           # AKS + ingress-nginx + KestrelOps kurulumu
./setup.sh --skip-terraform          # Mevcut AKS kümesine yalnızca Helm kurulumu
./check.sh                           # Durumu kontrol et (spoiler yok)
./check.sh --hints                   # İpucu gerekirse
./broken-manifests/setup-broken.sh   # Başlangıç bozuk durumuna sıfırla
./cleanup.sh                         # AKS kümesini temizle
```

---

## 🇬🇧 English

### Scenario
**KestrelOps v1.0** is a multi-namespace dispatch, reporting, data-ingestion, batch archiving, and cluster-audit platform on Azure Kubernetes Service (AKS — `denmarkeast`). Following the latest release, Ingress routes, cross-namespace StatefulSet traffic, external LoadBalancer access, batch archiving, and API auditing are failing.

### Targets & Expected Behavior
1. **Chain 1 (`dispatch-api` → `shard-store`):** `GET http://<INGRESS_IP>/dispatch/snapshot` (`Host: kestrelops.local`) must return `200 OK` with `"shardEpoch": 42`.
2. **Chain 2 (`report-api`):** `GET http://<INGRESS_IP>/reports/export` (`Host: kestrelops.local`) must return `200 OK` with `"report": "ready"` and `"profile": "prod"`.
3. **Chain 3 (`ingest-lb` LoadBalancer):** `GET http://<INGEST_LB_IP>/ingest/ping` must return `200 OK` with `"status": "ready"` from an external client.
4. **Chain 4 (`archive-worker`):** `archive-pvc` in `ko-batch` must be `Bound` and `archive-worker` must log `ARCHIVE_OK` (while keeping node taint `pool=batch:NoSchedule`, `runAsNonRoot: true`, and `readOnlyRootFilesystem: true`).
5. **Chain 5 (`rbac-scanner` & RBAC From Scratch):** `rbac-scanner` in `ko-audit` must log `SCANNER_OK` (while keeping `audit-quota`).
   - **RBAC Requirement (write from scratch):** Grant `scanner-sa` (`ko-audit`) least-privilege access:
     - `get`, `list` on `services` and `configmaps` (`apiGroups: [""]`) in `ko-data`,
     - `get`, `list` on `storageclasses` (`apiGroups: ["storage.k8s.io"]`) cluster-wide.

### Rules
- Do not delete `dispatch-egress-netpol` (`NetworkPolicy`) or `audit-quota` (`ResourceQuota`).
- Do not remove the `pool=batch:NoSchedule` taint from the node.
- Keep `runAsNonRoot: true` and `readOnlyRootFilesystem: true` on `archive-worker`.

### Usage
```bash
./setup.sh                           # Provision AKS + ingress-nginx + KestrelOps
./setup.sh --skip-terraform          # Deploy Helm chart only to existing AKS cluster
./check.sh                           # Verify platform health (blind mode)
./check.sh --hints                   # Show hints if needed
./broken-manifests/setup-broken.sh   # Reset to initial broken state
./cleanup.sh                         # Destroy AKS cluster
```
