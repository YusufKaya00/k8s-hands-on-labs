# FluxMesh v1.0 (Lab 46) — Solution & Root Cause Analysis

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Kök Nedenler ve Çözümler (4 Zincir / 8 Kök Neden)

1. **Zincir 1 (`gateway-api` → `pricing-svc`, `GET /pricing/quote`)**
   - **Hata 1A (Ingress `ingressClassName` — `values.yaml`):** `pricing-ingress` üzerinde `gatewayApi.ingress.className: traefik` tanımlı olduğu için `ingress-nginx` bu kuralı işlemez (`404`). `nginx` yapılmalıdır.
   - **Hata 1B (Service `targetPort` — `templates/core.yaml`):** `pricing-svc` servisi `targetPort: 8081` yönlendirir; oysa `pricing-api` `8080` portunda dinler (`502`). `templates/core.yaml` içinde `pricing-svc` `targetPort: 8080` (veya `{{ .Values.pricingApi.service.containerPort }}`) yapılmalıdır.

2. **Zincir 2 (`upload-api`, `POST /upload/check`)**
   - **Hata 2A (`runAsNonRoot` + `runAsUser: 0` — `values.yaml`):** `uploadApi.securityContext` hem `runAsNonRoot: true` hem `runAsUser: 0` içerdiği için pod `CreateContainerConfigError` verir. `runAsNonRoot: true` korunarak `runAsUser: 1000` yapılmalıdır.
   - **Hata 2B (Ingress `proxy-body-size` — `templates/edge.yaml`):** `upload-ingress` üzerinde `nginx.ingress.kubernetes.io/proxy-body-size: "256k"` sabitlidir; 1.5 MB POST isteği `413` döner. `templates/edge.yaml` içinde `"4m"` (veya üzeri) yapılmalıdır.

3. **Zincir 3 (`inventory-api` → `stock-db`, `GET /inventory/items`)**
   - **Hata 3A (`secretKeyRef` anahtar uyuşmazlığı — `templates/core.yaml`):** `inventory-api` ortam değişkeni `stock-db-secret` içinde `DB_TOKEN` arar; oysa Secret `DB_API_KEY` tanımlar (`CreateContainerConfigError`). `templates/core.yaml` içinde `key: DB_API_KEY` yapılmalıdır.
   - **Hata 3B (`NetworkPolicy` DNS Egress eksikliği — `templates/core.yaml`):** `inventory-egress-netpol` yalnızca `stock-db` TCP `8080` çıkışına izin verir, `kube-system` DNS (UDP/TCP `53`) çıkışını engeller. `inventory-egress-netpol` silinmeden `kube-system` port `53` (UDP/TCP) egress kuralı eklenmelidir.

4. **Zincir 4 (`config-watcher` — `flux-ops`)**
   - **Hata 4A (`LimitRange` aşımı — `values.yaml`):** `ops-container-limits` en fazla `250m` CPU / `256Mi` RAM izin verir; `configWatcher.resources` `500m`/`512Mi` ister. `LimitRange` korunarak `100m`/`128Mi` request ve `200m`/`192Mi` limit verilmelidir.
   - **Hata 4B (Olmayan `ServiceAccount` — `values.yaml`):** `configWatcher.serviceAccountName: watcher-admin-sa` mevcut değildir. RBAC bağlı `config-watcher-sa` yapılmalıdır.

### Çözümü Uygulama
Yukarıdaki `templates/edge.yaml` ve `templates/core.yaml` düzeltmelerini yaptıktan sonra:
```bash
helm upgrade --install fluxmesh ./helm/fluxmesh -f ./solution/values-solution.yaml
./check.sh
```

---

## 🇬🇧 English

### Root Causes & Fixes (4 Chains / 8 Root Causes)

1. **Chain 1 (`gateway-api` → `pricing-svc`, `GET /pricing/quote`)**
   - **Bug 1A (Ingress `ingressClassName` — `values.yaml`):** `pricing-ingress` sets `gatewayApi.ingress.className: traefik` instead of `nginx` (`404`). Set it to `nginx`.
   - **Bug 1B (Service `targetPort` — `templates/core.yaml`):** `pricing-svc` forwards to `targetPort: 8081` while `pricing-api` listens on `8080` (`502`). Update `pricing-svc` in `templates/core.yaml` to `targetPort: 8080`.

2. **Chain 2 (`upload-api`, `POST /upload/check`)**
   - **Bug 2A (`runAsNonRoot` + `runAsUser: 0` — `values.yaml`):** `uploadApi.securityContext` sets `runAsNonRoot: true` with `runAsUser: 0` (`CreateContainerConfigError`). Keep `runAsNonRoot: true` and set `runAsUser: 1000`.
   - **Bug 2B (Ingress `proxy-body-size` — `templates/edge.yaml`):** `upload-ingress` sets `nginx.ingress.kubernetes.io/proxy-body-size: "256k"`, causing `413` on a 1.5 MB POST. Change it to `"4m"` (or higher) in `templates/edge.yaml`.

3. **Chain 3 (`inventory-api` → `stock-db`, `GET /inventory/items`)**
   - **Bug 3A (`secretKeyRef` key mismatch — `templates/core.yaml`):** `inventory-api` references `DB_TOKEN` while `stock-db-secret` defines `DB_API_KEY` (`CreateContainerConfigError`). Update `key: DB_API_KEY` in `templates/core.yaml`.
   - **Bug 3B (`NetworkPolicy` missing DNS egress — `templates/core.yaml`):** `inventory-egress-netpol` allows TCP `8080` to `stock-db` but omits UDP/TCP `53` egress to `kube-system`. Add DNS egress (UDP/TCP `53` to `kube-system`) without deleting the `NetworkPolicy`.

4. **Chain 4 (`config-watcher` — `flux-ops`)**
   - **Bug 4A (`LimitRange` violation — `values.yaml`):** `ops-container-limits` caps containers at `250m` CPU / `256Mi` RAM while `configWatcher.resources` requests `500m`/`512Mi`. Lower resources to `100m`/`128Mi` requests and `200m`/`192Mi` limits while keeping `LimitRange`.
   - **Bug 4B (Missing `ServiceAccount` — `values.yaml`):** `configWatcher.serviceAccountName` points to non-existent `watcher-admin-sa`. Change it to `config-watcher-sa`.

### Apply Reference Solution
After applying the `templates/edge.yaml` and `templates/core.yaml` fixes above:
```bash
helm upgrade --install fluxmesh ./helm/fluxmesh -f ./solution/values-solution.yaml
./check.sh
```
