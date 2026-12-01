# NexusGrid v1.0 (Lab 45) — Solution & Root Cause Analysis

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe

### Kök Nedenler ve Çözümler

1. **Zincir 1 (`order-api` → `ledger-svc`)**
   - **Hata 1A (Ingress `pathType`):** `order-ingress` üzerinde `/orders` yolu `pathType: Exact` tanımlı olduğu için `/orders/status` isteği `404` döner. `orderApi.ingress.pathType: Prefix` yapılmalıdır.
   - **Hata 1B (NetworkPolicy Port):** `grid-data` içindeki `ledger-netpol` yalnızca `9090` portuna izin verir; oysa `ledger-api` `8080` portunda dinler. `ledgerApi.networkPolicyPort: 8080` yapılmalıdır (`NetworkPolicy` silinmemelidir).

2. **Zincir 2 (`catalog-api`)**
   - **Hata 2A (Service Selector):** `catalog-svc` seçicisi `app: catalog-service` olduğu için `Endpoints` boştur. `catalogApi.serviceSelectorApp: catalog-api` yapılmalıdır.
   - **Hata 2B (ReadinessProbe):** `catalog-api` `/healthz` sunar ancak probe `/readyz` kontrol eder. `catalogApi.readinessPath: /healthz` yapılmalıdır.

3. **Zincir 3 (`cache-proxy` → `cache-node`)**
   - **Hata 3A (`readOnlyRootFilesystem` + Mount Path):** `cache-node` başlangıçta `/var/cache/grid/status.json` yazar ancak `emptyDir` `/tmp/grid-cache` dizinine bağlıdır. `cacheNode.cacheMountPath: /var/cache/grid` yapılmalıdır (`readOnlyRootFilesystem: true` korunmalıdır).
   - **Hata 3B (Headless StatefulSet `serviceName`):** `cache-proxy` `cache-node-0.cache-headless.grid-data.svc.cluster.local` adresini arar ancak StatefulSet `serviceName: cache-svc` kullanır. `cacheNode.serviceName: cache-headless` yapılıp StatefulSet yeniden oluşturulmalıdır (`serviceName` alanı immutable'dır).

4. **Zincir 4 (`report-sync`)**
   - **Hata 4A (`ResourceQuota`):** `report-sync` bellek isteği (`512Mi`) `ops-quota` limitini (`128Mi` request / `256Mi` limit) aşar. `reportSync.resources` `64Mi`/`128Mi` olarak düşürülmelidir.
   - **Hata 4B (RBAC):** `report-sync-role` yalnızca `get`, `list` yetkisine sahiptir. `patch` ve `update` eklenmelidir.

5. **Zincir 5 (`node-inspector`)**
   - **Hata 5 (Taint / Toleration):** Worker node `dedicated=ops:NoSchedule` taint'ine sahiptir; DaemonSet toleration değeri `monitoring` olarak kalmıştır. `nodeInspector.tolerationValue: ops` yapılmalıdır.

### Tek Komutla Çözümü Uygulama
```bash
kubectl delete statefulset cache-node -n grid-data --ignore-not-found=true
helm upgrade --install nexusgrid ./helm/nexusgrid -f ./solution/values-solution.yaml
./check.sh
```

---

## 🇬🇧 English

### Root Causes & Fixes

1. **Chain 1 (`order-api` → `ledger-svc`)**
   - **Bug 1A (Ingress `pathType`):** `order-ingress` uses `pathType: Exact` on `/orders`, returning `404` for `/orders/status`. Change `orderApi.ingress.pathType` to `Prefix`.
   - **Bug 1B (NetworkPolicy Port):** `ledger-netpol` in `grid-data` allows TCP `9090` while `ledger-api` listens on `8080`. Set `ledgerApi.networkPolicyPort: 8080` (do not delete the NetworkPolicy).

2. **Chain 2 (`catalog-api`)**
   - **Bug 2A (Service Selector):** `catalog-svc` selects `app: catalog-service`, leaving `Endpoints` empty. Set `catalogApi.serviceSelectorApp: catalog-api`.
   - **Bug 2B (ReadinessProbe):** Probe targets `/readyz`, while the app serves `/healthz`. Set `catalogApi.readinessPath: /healthz`.

3. **Chain 3 (`cache-proxy` → `cache-node`)**
   - **Bug 3A (`readOnlyRootFilesystem` + Mount Path):** `cache-node` writes `/var/cache/grid/status.json`, but `emptyDir` is mounted at `/tmp/grid-cache`. Set `cacheNode.cacheMountPath: /var/cache/grid` while preserving `readOnlyRootFilesystem: true`.
   - **Bug 3B (Headless StatefulSet `serviceName`):** `cache-node` sets `serviceName: cache-svc` instead of `cache-headless`, breaking per-pod DNS resolution. Set `cacheNode.serviceName: cache-headless` and recreate the StatefulSet (immutable field).

4. **Chain 4 (`report-sync`)**
   - **Bug 4A (`ResourceQuota`):** `report-sync` requests `512Mi` RAM, exceeding `ops-quota`. Lower requests/limits to `64Mi`/`128Mi`.
   - **Bug 4B (RBAC):** `report-sync-role` lacks `patch` and `update` verbs on `configmaps/sync-status`. Add both verbs.

5. **Chain 5 (`node-inspector`)**
   - **Bug 5 (Taint / Toleration):** The ops worker node is tainted `dedicated=ops:NoSchedule`, whereas the DaemonSet tolerates `monitoring`. Set `nodeInspector.tolerationValue: ops`.

### Apply Reference Solution
```bash
kubectl delete statefulset cache-node -n grid-data --ignore-not-found=true
helm upgrade --install nexusgrid ./helm/nexusgrid -f ./solution/values-solution.yaml
./check.sh
```
