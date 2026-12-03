# PulseGrid v1.0 (Lab 47) — Solution & Root Cause Analysis

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Kök Nedenler ve Çözümler (4 Zincir / 8 Kök Neden)

1. **Zincir 1 (`orders-api`, `GET /orders/status`)**
   - **Hata 1A (Service `selector` uyuşmazlığı — `templates/edge.yaml`):** `orders-svc` servisi `app: order-api` etiketini seçer; oysa `orders-api` pod'ları `app: orders-api` etiketlidir (`0` Endpoint, `503`). `templates/edge.yaml` içinde `orders-svc` selector'ı `app: orders-api` yapılmalıdır.
   - **Hata 1B (`readinessProbe` yanlış path — `values.yaml`):** `ordersApi.probes.readiness.path: /health` tanımlıdır; oysa uygulama `/readyz` endpoint'inde `200` döner (`0/1` Ready). `values.yaml` içinde `/readyz` yapılmalıdır.

2. **Zincir 2 (`report-api`, `GET /reports/slow`)**
   - **Hata 2A (`readOnlyRootFilesystem: true` + yazılabilir `/tmp` eksikliği — `templates/edge.yaml`):** `report-api` başlangıçta `/tmp/report.cache` yazar ancak `readOnlyRootFilesystem: true` olduğu için `CrashLoopBackOff` olur. `readOnlyRootFilesystem: true` korunarak `templates/edge.yaml` içinde `/tmp` için `emptyDir` volume ve `volumeMounts` eklenmelidir.
   - **Hata 2B (Ingress `proxy-read-timeout` — `templates/edge.yaml`):** `report-api` yanıtı `4s` sürerken `report-ingress` üzerinde `nginx.ingress.kubernetes.io/proxy-read-timeout: "2"` tanımlıdır (`504`). `"15"` (veya `>= 10`) yapılmalıdır.

3. **Zincir 3 (`ledger-api` → `vault-svc`, `GET /ledger/balance`)**
   - **Hata 3A (Ingress `host` yazım hatası — `values.yaml`):** `ledgerApi.ingress.host: pulsegrid.locl` olarak yanlış yazılmıştır (`404`). `pulsegrid.local` yapılmalıdır.
   - **Hata 3B (`NetworkPolicy` yanlış `namespaceSelector` — `templates/data.yaml`):** `vault-ingress-netpol` yalnızca `pulse-ops` namespace'inden TCP `8080` trafiğine izin verir; `ledger-api` ise `pulse-edge` içindedir (`502`). `vault-ingress-netpol` silinmeden `kubernetes.io/metadata.name: {{ .Values.namespaces.edge }}` olarak güncellenmelidir.

4. **Zincir 4 (`audit-sync` — `pulse-ops`)**
   - **Hata 4A (`ResourceQuota` aşımı — `values.yaml`):** `ops-quota` en fazla `256Mi` memory request / `512Mi` memory limit izin verir; `auditSync` `2` replika × `256Mi` request istediği için pod'lar oluşturulamaz. `ResourceQuota` korunarak `auditSync.resources` `64Mi` request / `128Mi` limit olacak şekilde düşürülmelidir.
   - **Hata 4B (RBAC `Role` eksik verb — `templates/ops.yaml`):** `audit-sync-role` `configmaps` üzerinde yalnızca `["watch"]` iznine sahiptir; liste isteği `403 Forbidden` döner. `verbs: ["get", "list", "watch"]` yapılmalıdır.

### Çözümü Uygulama
`templates/edge.yaml`, `templates/data.yaml` ve `templates/ops.yaml` düzeltmelerini yaptıktan sonra:
```bash
helm upgrade --install pulsegrid ./helm/pulsegrid -f ./solution/values-solution.yaml
./check.sh
```

---

## 🇬🇧 English

### Root Causes & Fixes (4 Chains / 8 Root Causes)

1. **Chain 1 (`orders-api`, `GET /orders/status`)**
   - **Bug 1A (Service `selector` mismatch — `templates/edge.yaml`):** `orders-svc` selects `app: order-api` while `orders-api` pods carry `app: orders-api` (`0` Endpoints, `503`). Fix selector to `app: orders-api`.
   - **Bug 1B (`readinessProbe` wrong path — `values.yaml`):** `ordersApi.probes.readiness.path` is `/health` instead of `/readyz` (`0/1` Ready). Set it to `/readyz`.

2. **Chain 2 (`report-api`, `GET /reports/slow`)**
   - **Bug 2A (`readOnlyRootFilesystem: true` without writable `/tmp` — `templates/edge.yaml`):** `report-api` writes `/tmp/report.cache` and crashes under `readOnlyRootFilesystem: true`. Keep `readOnlyRootFilesystem: true` and mount an `emptyDir` volume at `/tmp`.
   - **Bug 2B (Ingress `proxy-read-timeout` — `templates/edge.yaml`):** `report-ingress` sets `nginx.ingress.kubernetes.io/proxy-read-timeout: "2"` while the endpoint takes `4s` (`504`). Raise it to `"15"`.

3. **Chain 3 (`ledger-api` → `vault-svc`, `GET /ledger/balance`)**
   - **Bug 3A (Ingress `host` typo — `values.yaml`):** `ledgerApi.ingress.host` is `pulsegrid.locl` (`404`). Fix it to `pulsegrid.local`.
   - **Bug 3B (`NetworkPolicy` wrong `namespaceSelector` — `templates/data.yaml`):** `vault-ingress-netpol` allows ingress from `pulse-ops` instead of `pulse-edge` (`502`). Update `namespaceSelector` to `pulse-edge` while keeping the `NetworkPolicy`.

4. **Chain 4 (`audit-sync` — `pulse-ops`)**
   - **Bug 4A (`ResourceQuota` exceeded — `values.yaml`):** `ops-quota` caps memory requests at `256Mi` and limits at `512Mi`, while 2 replicas of `audit-sync` request `256Mi` each. Lower `auditSync.resources` to `64Mi` request / `128Mi` limit while keeping `ops-quota`.
   - **Bug 4B (RBAC `Role` missing verbs — `templates/ops.yaml`):** `audit-sync-role` only allows `["watch"]` on `configmaps` (`403 Forbidden`). Update `verbs` to `["get", "list", "watch"]`.

### Applying the Solution
After applying the template fixes in `templates/edge.yaml`, `templates/data.yaml`, and `templates/ops.yaml`:
```bash
helm upgrade --install pulsegrid ./helm/pulsegrid -f ./solution/values-solution.yaml
./check.sh
```
