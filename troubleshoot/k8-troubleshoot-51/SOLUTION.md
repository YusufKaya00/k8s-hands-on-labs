# Solution — k8-troubleshoot-51 (PulseGrid v1.0 — AKS)

## 🇹🇷 Türkçe — 5 Zincir / 10 Kök Neden (5 Network/Cloud + 5 Genel Obje)

1. **Chain 1 (`ingest-api` — `pg-ingress`):**
   - `ingest-api` `readinessProbe.httpGet.path` değeri `/readyz`, ancak uygulama yalnızca `/healthz` ve `/ingest` sunuyor (`0/1 Ready`, Endpoints boş). Path `/healthz` yapılmalı.
   - `ingest-ingress` içinde `ingressClassName: nginx-external` tanımlı, AKS üzerindeki controller `nginx`. `ingressClassName: nginx` yapılmalı.
2. **Chain 2 (`gateway-api` → `telemetry-svc` — `pg-ingress` → `pg-core`):**
   - `gateway-ingress` `backend.service.port.number: 8080` hedefliyor, ancak `gateway-svc` port `80` dinliyor (`503`). `80` yapılmalı.
   - `gateway-egress-netpol` yalnızca `pg-core:8080` çıkışına izin veriyor; `kube-system` (`k8s-app: kube-dns`) için `53/UDP` ve `53/TCP` DNS egress kuralı eksik.
   - `gateway-api` `UPSTREAM_URL` port `8080` çağırıyor, ancak `telemetry-svc` Service `port: 8081` üzerinden dinliyor. `telemetry-svc` Service portu `8080` yapılmalı (veya `UPSTREAM_URL` ve NetPol portu `8081` ile eşleştirilmeli).
3. **Chain 3 (`archive-writer` — `pg-data`):**
   - `pg-data` namespace'inde `data-quota` (`ResourceQuota`) aktif olduğundan `resources.requests`/`limits` tanımlı olmayan `archive-writer` pod'u oluşturulamıyor (`FailedCreate`). Quota içinde `requests` ve `limits` eklenmeli.
   - `archive-writer` `runAsNonRoot: true`, `runAsUser: 1000` ile çalışıyor ancak Azure Disk PVC (`/data`) root sahipliğinde bağlanıyor (`Permission denied`). Pod `securityContext.fsGroup: 1000` eklenmeli (`runAsNonRoot: true` korunmalı).
4. **Chain 4 (`alert-relay` — `pg-core`):**
   - `alert-relay` Deployment `envFrom.configMapRef.name: alert-config` arıyor, ancak ConfigMap'in adı `alerts-config` (`CreateContainerConfigError`). `alerts-config` olarak düzeltilmeli.
   - `alert-relay-lb` (`LoadBalancer`) selector'ı `{ app: alert-relay, tier: edge }`, ancak pod label'ları `{ app: alert-relay, tier: core }`. Selector `tier: core` yapılmalı.
5. **Chain 5 (`cluster-auditor` — `pg-audit`, Sıfırdan RBAC):**
   - `pg-core` namespace'inde `pods` ve `services` için `get`, `list` yetkili bir `Role` + `RoleBinding` (`subject: ServiceAccount auditor-sa, namespace: pg-audit`) oluşturulmalı.
   - Cluster genelinde `nodes` için `get`, `list` yetkili bir `ClusterRole` + `ClusterRoleBinding` oluşturulmalı.

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pg-core-auditor-role
  namespace: pg-core
rules:
  - apiGroups: [""]
    resources: ["pods", "services"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: pg-core-auditor-rb
  namespace: pg-core
subjects:
  - kind: ServiceAccount
    name: auditor-sa
    namespace: pg-audit
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: pg-core-auditor-role
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: pg-node-auditor-cr
rules:
  - apiGroups: [""]
    resources: ["nodes"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: pg-node-auditor-crb
subjects:
  - kind: ServiceAccount
    name: auditor-sa
    namespace: pg-audit
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: pg-node-auditor-cr
```

---

## 🇬🇧 English — 5 Chains / 10 Root Causes

1. **Chain 1:** Change `ingest-api` `readinessProbe` path to `/healthz` and set `ingest-ingress` `ingressClassName: nginx`.
2. **Chain 2:** Set `gateway-ingress` backend service port to `80`, add `53/UDP` + `53/TCP` egress to `kube-system` (`k8s-app: kube-dns`) in `gateway-egress-netpol`, and align `telemetry-svc` Service port (`8080`) with `UPSTREAM_URL`.
3. **Chain 3:** Add `resources` (`requests`/`limits`) to `archive-writer` to satisfy `data-quota` and set `spec.template.spec.securityContext.fsGroup: 1000` while keeping `runAsNonRoot: true`.
4. **Chain 4:** Fix `alert-relay` `configMapRef.name` to `alerts-config` and update `alert-relay-lb` selector to `tier: core`.
5. **Chain 5:** Create a namespaced `Role` + `RoleBinding` in `pg-core` (`get`/`list` on `pods`, `services`) and a `ClusterRole` + `ClusterRoleBinding` (`get`/`list` on `nodes`) bound to `auditor-sa` in `pg-audit`.
