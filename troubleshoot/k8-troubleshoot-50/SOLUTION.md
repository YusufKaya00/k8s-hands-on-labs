# Solution — k8-troubleshoot-50 (NovaPay v1.0 — AKS)

## 🇹🇷 Türkçe — 5 Zincir / 10 Kök Neden (5 Network/Cloud + 5 Genel Obje)

1. **Chain 1 (`checkout-api` — `np-edge`):**
   - `checkout-secrets` içinde anahtar adı `SIGNING_KEY`, ancak `checkout-api` Deployment `secretKeyRef.key: API_SIGNING_KEY` arıyor (`CreateContainerConfigError`). Anahtar adları eşleştirilmeli.
   - `checkout-ingress` içinde `path: /checkout` için `pathType: Exact` tanımlı, istemciler `/checkout/status` çağırıyor (404). `pathType: Prefix` yapılmalı.
2. **Chain 2 (`webhook-relay` — `np-edge`):**
   - `webhook-relay` Deployment `nodeSelector: { workload: edge-gw }` istiyor ama AKS node'larında bu label yok (`Pending`). `nodeSelector` kaldırılmalı veya bir node'a `workload=edge-gw` etiketi eklenmeli.
   - `webhook-relay-svc` (`LoadBalancer`) `targetPort: http-web` kullanıyor, ancak container port adı `http` (`8080`). `targetPort: http` veya `8080` yapılmalı.
3. **Chain 3 (`payment-api` → `fraud-svc` — `np-payments` → `np-ledger`):**
   - `fraud-svc` selector'ı `{ app: fraud-engine, version: v2 }` iken pod label'ı yalnızca `app: fraud-engine` (Endpoints boş). `version: v2` selector'dan kaldırılmalı veya pod'a eklenmeli.
   - `fraud-ingress-netpol` `namespaceSelector` değeri `np-edge` yerine `np-payments` olmalı.
4. **Chain 4 (`settlement-worker` — `np-ledger`):**
   - `settlement-pvc` Azure Disk (`managed-csi`) üzerinde `ReadWriteMany` istiyor (`Pending`). `ReadWriteOnce` yapılıp PVC yeniden oluşturulmalı.
   - `settlement-worker` `readOnlyRootFilesystem: true` ile `/tmp/state.json` yazıyor (`Read-only file system`). `readOnlyRootFilesystem: true` korunarak `/tmp` için `emptyDir` volume mount edilmeli.
5. **Chain 5 (`quota-reporter` — `np-ops`):**
   - `ops-limitrange` (`max.cpu: 200m`) nedeniyle `quota-reporter` `limits.cpu: 500m` ile oluşturulamıyor (`FailedCreate`). `limits.cpu: 150m` (≤ `200m`) yapılmalı.
   - `namespaces` cluster-scoped bir kaynaktır; namespaced `Role`/`RoleBinding` yerine `ClusterRole` + `ClusterRoleBinding` tanımlanmalı.

---

## 🇬🇧 English — 5 Chains / 10 Root Causes

1. **Chain 1:** Align `checkout-secrets` key (`API_SIGNING_KEY`) and set `checkout-ingress` `pathType: Prefix`.
2. **Chain 2:** Remove/satisfy `nodeSelector: { workload: edge-gw }` on `webhook-relay` and match `webhook-relay-svc` `targetPort` to `http` (`8080`).
3. **Chain 3:** Fix `fraud-svc` selector (`app: fraud-engine`) and update `fraud-ingress-netpol` `namespaceSelector` to `np-payments`.
4. **Chain 4:** Recreate `settlement-pvc` with `ReadWriteOnce` for `managed-csi` and mount an `emptyDir` volume at `/tmp` while keeping `readOnlyRootFilesystem: true`.
5. **Chain 5:** Lower `quota-reporter` `limits.cpu` to `<= 200m` within `ops-limitrange` and replace `Role`/`RoleBinding` with `ClusterRole`/`ClusterRoleBinding` for `namespaces`.
