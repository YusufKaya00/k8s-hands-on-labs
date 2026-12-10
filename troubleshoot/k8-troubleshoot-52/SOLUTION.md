# Solution — k8-troubleshoot-52 (VectorMesh v1.0 — AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe — 5 Zincir / 12 Kök Neden (6 Network/Akış + 6 Genel Obje)

1. **Chain 1 (`catalog-api` → `inventory-alias` → `inventory-svc` — `vm-edge` → `vm-mesh`):**
   - **1A (`templates/10-catalog-flow.yaml` — Ingress `pathType`):** `catalog-ingress` üzerinde `path: /catalog` için `pathType: Exact` tanımlı; `/catalog/items` isteği `404` döner. `pathType: Prefix` yapılmalı.
   - **1B (`templates/10-catalog-flow.yaml` — `ExternalName` FQDN):** `inventory-alias` Service'i `inventory-svc.vm-data.svc.cluster.local` adresine yönleniyor; oysa `inventory-svc` `vm-mesh` namespace'inde. `inventory-svc.vm-mesh.svc.cluster.local` yapılmalı.
   - **1C (`templates/10-catalog-flow.yaml` — `NetworkPolicy` Ingress):** `inventory-ingress-netpol` yalnızca `vm-ops` namespace'inden gelen trafiğe izin veriyor. `kubernetes.io/metadata.name: vm-edge` yapılmalı.

2. **Chain 2 (`query-api` → `shard-0.shard-headless` — `vm-edge` → `vm-data`):**
   - **2A (`templates/20-query-statefulset.yaml` — StatefulSet `serviceName`):** `shard` StatefulSet'i `serviceName: shard-svc` kullanıyor; oysa headless Service adı `shard-headless`. `serviceName: shard-headless` yapılıp StatefulSet yeniden oluşturulmalı (`kubectl delete sts shard -n vm-data`).
   - **2B (`templates/20-query-statefulset.yaml` — `NetworkPolicy` DNS Egress):** `query-egress-netpol` yalnızca `vm-data:8080` çıkışına izin veriyor; `kube-system` (`k8s-app: kube-dns`) için `53/UDP` ve `53/TCP` DNS egress kuralı eklenmeli.
   - **2C (`values.yaml` — `InitContainer` portu):** `queryApi.initCheckUrl` port `9090` kontrol ediyor; `shard` pod'u `8080` dinlediği için `Init:CrashLoopBackOff` oluşuyor. `:8080/healthz` yapılmalı.

3. **Chain 3 (`edge-lb` LoadBalancer — `vm-edge`):**
   - **3A (`values.yaml` — Service `targetPort`):** `edge-lb-svc` `targetPort: 9000` hedefliyor; container `8080` dinliyor. `targetPort: 8080` yapılmalı.
   - **3B (`values.yaml` — `readinessProbe` path):** `edge-lb` `readinessProbe.httpGet.path: /ready` tanımlı; uygulama `/healthz` sunuyor. `externalTrafficPolicy: Local` altında pod Ready olmadığı için Azure LB trafiği düşürüyor. `/healthz` yapılmalı.

4. **Chain 4 (`node-inspector` DaemonSet — `vm-ops`):**
   - **4A (`values.yaml` — DaemonSet `nodeSelector`):** `nodeSelector: { monitoring: enabled }` hiçbir node ile eşleşmiyor (`DESIRED: 0`). `nodeSelector: {}` yapılmalı (veya tüm node'lar etiketlenmeli).
   - **4B (`templates/40-node-inspector.yaml` — `readOnlyRootFilesystem` + `emptyDir`):** Container `/tmp/node-heartbeat.json` yazıyor ancak `readOnlyRootFilesystem: true` aktif. `readOnlyRootFilesystem: true` korunarak `/tmp` için `emptyDir` volume ve `volumeMount` eklenmeli.

5. **Chain 5 (`mesh-snapshotter` CronJob & Sıfırdan RBAC — `vm-ops`):**
   - **5A (`values.yaml` — CronJob `suspend`):** `meshSnapshotter.suspend: true` olduğu için Job tetiklenmiyor. `suspend: false` yapılmalı.
   - **5B (Sıfırdan RBAC):** `snapshotter-sa` (`vm-ops`) için `vm-mesh`'te `pods` ve `services` (`get`, `list`) veren `Role` + `RoleBinding`, küme genelinde `nodes` (`get`, `list`) veren `ClusterRole` + `ClusterRoleBinding` oluşturulmalı:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: vm-mesh-snapshotter-role
  namespace: vm-mesh
rules:
  - apiGroups: [""]
    resources: ["pods", "services"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: vm-mesh-snapshotter-rb
  namespace: vm-mesh
subjects:
  - kind: ServiceAccount
    name: snapshotter-sa
    namespace: vm-ops
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: vm-mesh-snapshotter-role
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: vm-node-snapshotter-cr
rules:
  - apiGroups: [""]
    resources: ["nodes"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: vm-node-snapshotter-crb
subjects:
  - kind: ServiceAccount
    name: snapshotter-sa
    namespace: vm-ops
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: vm-node-snapshotter-cr
```

---

## 🇬🇧 English — 5 Chains / 12 Root Causes

1. **Chain 1:** Set `catalog-ingress` `pathType: Prefix`, fix `inventory-alias` ExternalName to `inventory-svc.vm-mesh.svc.cluster.local`, and update `inventory-ingress-netpol` `namespaceSelector` to `vm-edge`.
2. **Chain 2:** Fix `shard` StatefulSet `serviceName: shard-headless` (recreate StatefulSet), add `kube-system` DNS `53/UDP+TCP` egress to `query-egress-netpol`, and change `queryApi.initCheckUrl` port to `8080`.
3. **Chain 3:** Fix `edge-lb-svc` `targetPort: 8080` and `edge-lb` `readinessProbe.httpGet.path: /healthz` (keeping `externalTrafficPolicy: Local`).
4. **Chain 4:** Clear `nodeInspector.nodeSelector: {}` and mount an `emptyDir` at `/tmp` while keeping `readOnlyRootFilesystem: true`.
5. **Chain 5:** Set `meshSnapshotter.suspend: false` and create `Role`/`RoleBinding` (`vm-mesh` `pods`/`services`) + `ClusterRole`/`ClusterRoleBinding` (`nodes`) for `snapshotter-sa` in `vm-ops`.
