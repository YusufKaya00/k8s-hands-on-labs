# Solution — k8-troubleshoot-49 (CloudMesh v1.0 — AKS)

## 🇹🇷 Türkçe — 5 Zincir / 10 Kök Neden (5 Network/Cloud + 5 Genel Obje)

1. **Chain 1 (`edge-api`):**
   - `Ingress` `ingressClassName: nginx-internal` yerine `nginx` olmalı.
   - `edge-svc` `targetPort: 9000` yerine `8080` olmalı.
2. **Chain 2 (`gateway-lb`):**
   - `gateway-lb-svc` `selector` alanı `tier: public-gw` yerine `app: gateway-lb` olmalı (aksi halde Endpoints boş kalır).
   - `gateway-lb` `readinessProbe.httpGet.path` `/ready` yerine `/healthz` olmalı (`externalTrafficPolicy: Local` altında pod Ready olmazsa Azure LB health probe trafiği keser).
3. **Chain 3 (`orders-api` → `ledger-svc`):**
   - `orders-egress-netpol` içine CoreDNS için `UDP/TCP 53` egress izni eklenmeli (aksi halde DNS çözümlenemez).
   - `ledger-svc` `port: 80` iken `orders-api` `UPSTREAM_URL` `:8080` çağırıyor; ikisi eşleştirilmeli (`ledger-svc` `port: 8080` veya `UPSTREAM_URL` `:80`).
4. **Chain 4 (`audit-writer`):**
   - `audit-pvc` `storageClassName: managed-premium-zrs` yerine AKS'deki `managed-csi` olmalı (PVC immutable olduğu için silip yeniden oluşturun).
   - `audit-writer` pod `spec.securityContext.fsGroup: 1000` eklenmeli (aksi halde `runAsUser: 1000` ile Azure Disk'e yazarken `PermissionError` oluşur).
5. **Chain 5 (`cluster-auditor`):**
   - `cm-ops` içindeki `ops-quota` (`requests.memory: 128Mi`, `limits.memory: 256Mi`) nedeniyle `cluster-auditor` memory `512Mi` -> `requests: 64Mi`, `limits: 128Mi` yapılmalı.
   - `nodes` cluster-scoped bir kaynaktır; namespaced `Role`/`RoleBinding` yerine `ClusterRole` + `ClusterRoleBinding` tanımlanmalı.

---

## 🇬🇧 English — 5 Chains / 10 Root Causes

1. **Chain 1:** Fix `ingressClassName: nginx` and `edge-svc` `targetPort: 8080`.
2. **Chain 2:** Fix `gateway-lb-svc` selector to `app: gateway-lb` and `readinessProbe` path to `/healthz`.
3. **Chain 3:** Allow `UDP/TCP 53` egress in `orders-egress-netpol` and align `ledger-svc` port with `UPSTREAM_URL`.
4. **Chain 4:** Change `audit-pvc` `storageClassName` to `managed-csi` and add pod-level `securityContext.fsGroup: 1000`.
5. **Chain 5:** Lower `cluster-auditor` memory within `ops-quota` and replace namespaced `Role`/`RoleBinding` with `ClusterRole`/`ClusterRoleBinding` for `nodes`.
