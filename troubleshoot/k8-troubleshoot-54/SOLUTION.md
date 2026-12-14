# Solution — k8-troubleshoot-54 (KestrelOps v1.0 — AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe — 5 Zincir / 12 Kök Neden (6 Network/Cloud + 6 Genel Obje/Güvenlik)

1. **Chain 1 (`dispatch-api` → `shard-store` — `ko-edge` → `ko-data`):**
   - **1A (`templates/10-dispatch-shard.yaml` — Ingress `backend-protocol` — Network):** `dispatch-ingress` üzerinde `nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"` tanımlı, oysa `dispatch-svc` düz `HTTP` sunar (`502 Bad Gateway`). `"HTTP"` yapılmalı (veya annotation kaldırılmalı).
   - **1B (`templates/10-dispatch-shard.yaml` — Egress `NetworkPolicy` DNS 53 — Network):** `dispatch-egress-netpol` yalnızca `ko-data:8080` çıkışına izin verir, `kube-system` CoreDNS (`UDP/TCP 53`) çıkışını engeller. `kube-system` için `UDP/TCP 53` kuralı eklenmeli (`NetworkPolicy` silinmemeli).
   - **1C (`templates/10-dispatch-shard.yaml` — Headless StatefulSet `serviceName` — Network):** `shard-store` StatefulSet `serviceName: shard-svc` kullanır, ancak headless Service adı `shard-headless`'tır (`shard-store-0.shard-headless.ko-data.svc.cluster.local` çözümlenemez). `serviceName: shard-headless` yapılıp immutable StatefulSet silinerek yeniden oluşturulmalı (`kubectl delete statefulset shard-store -n ko-data`).

2. **Chain 2 (`report-api` — `ko-edge`):**
   - **2A (`templates/20-report-api.yaml` — ConfigMap volume `items[].key` — Obje):** `report-config` içinde anahtar `report.json`, ancak `report-api` volume tanımında `items: [{ key: settings.json, path: settings.json }]` arıyor (`MountVolume.SetUp failed`). `key: report.json` (veya ConfigMap anahtarı `settings.json`) yapılmalı.
   - **2B (`values.yaml` — Ingress `proxy-read-timeout` — Network):** `report-api` yanıtı 3 saniye sürerken `reportApi.ingress.proxyReadTimeout: "1"` nedeniyle `504 Gateway Time-out` döner. `"10"` (≥ `"5"`) yapılmalı.

3. **Chain 3 (`ingest-lb` Azure LoadBalancer — `ko-data`):**
   - **3A (`templates/30-ingest-lb.yaml` — Azure LB Internal Annotation — Cloud/Network):** `ingest-lb-svc` üzerinde `service.beta.kubernetes.io/azure-load-balancer-internal: "true"` olduğu için AKS özel (RFC1918) IP atar ve dışarıdan erişilemez. Annotation kaldırılmalı (veya `"false"` yapılmalı).
   - **3B (`values.yaml` — Service `targetPort` — Network):** `ingestLb.service.targetPort: 9090` tanımlı, container `8080` dinliyor. `targetPort: 8080` yapılmalı.

4. **Chain 4 (`archive-worker` — `ko-batch`):**
   - **4A (`templates/40-archive-worker.yaml` — Node Taint / Toleration `effect` — Obje):** Node üzerinde `pool=batch:NoSchedule` taint'i varken `archive-worker` toleration'ı `effect: NoExecute` kullanır (`Pending`). `effect: NoSchedule` yapılmalı (node taint'i kaldırılmamalı).
   - **4B (`values.yaml` — Azure Disk CSI `StorageClass` — Obje):** `archive-pvc` mevcut olmayan `managed-csi-ultra` StorageClass'ını ister (`Pending`). `storageClassName: managed-csi` yapılıp immutable PVC silinerek yeniden oluşturulmalı (`kubectl delete pvc archive-pvc -n ko-batch`).
   - **4C (`templates/40-archive-worker.yaml` — `readOnlyRootFilesystem` + `/tmp` `emptyDir` — Obje/Güvenlik):** Container `readOnlyRootFilesystem: true` ile `/tmp/archive.lock` dosyasına yazarken `Read-only file system` hatası alır. `readOnlyRootFilesystem: true` ve `runAsNonRoot: true` korunarak `/tmp` için `emptyDir` volume ve `volumeMount` eklenmeli.

5. **Chain 5 (`rbac-scanner` & Sıfırdan RBAC — `ko-audit`):**
   - **5A (`values.yaml` — `ResourceQuota` `limits.cpu` — Obje):** `audit-quota` en fazla `limits.cpu: 200m` izin verirken `rbacScanner.resources.limits.cpu: 400m` nedeniyle pod oluşturulamaz (`FailedCreate`). `limits.cpu: 150m` yapılmalı (`audit-quota` silinmemeli).
   - **5B (Sıfırdan RBAC — Obje/Güvenlik):** `scanner-sa` (`ko-audit`) için `ko-data` içinde `services` ve `configmaps` (`get`, `list`) veren `Role` + `RoleBinding` ve küme genelinde `storage.k8s.io`/`storageclasses` (`get`, `list`) veren `ClusterRole` + `ClusterRoleBinding` oluşturulmalı (`solution/rbac-solution.yaml`):

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: ko-data-reader
  namespace: ko-data
rules:
  - apiGroups: [""]
    resources: ["services", "configmaps"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: ko-data-reader-binding
  namespace: ko-data
subjects:
  - kind: ServiceAccount
    name: scanner-sa
    namespace: ko-audit
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: ko-data-reader
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: ko-storageclass-reader
rules:
  - apiGroups: ["storage.k8s.io"]
    resources: ["storageclasses"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: ko-storageclass-reader-binding
subjects:
  - kind: ServiceAccount
    name: scanner-sa
    namespace: ko-audit
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: ko-storageclass-reader
```

### Hızlı Referans Uygulama
```bash
cp solution/templates/*.yaml helm/kestrelops/templates/
kubectl delete statefulset shard-store -n ko-data --ignore-not-found
kubectl delete pvc archive-pvc -n ko-batch --ignore-not-found
helm upgrade --install kestrelops ./helm/kestrelops -f ./solution/values-solution.yaml
kubectl apply -f ./solution/rbac-solution.yaml
./check.sh
```

---

## 🇬🇧 English — 5 Chains / 12 Root Causes (6 Network/Cloud + 6 General Objects/Security)

1. **Chain 1 (`dispatch-api` → `shard-store`):**
   - **1A:** Change `dispatch-ingress` `nginx.ingress.kubernetes.io/backend-protocol` from `"HTTPS"` to `"HTTP"` (or remove it).
   - **1B:** Add `kube-system` `UDP/TCP 53` egress rule to `dispatch-egress-netpol` (keep the NetworkPolicy).
   - **1C:** Fix `shard-store` StatefulSet `serviceName` from `shard-svc` to `shard-headless` (delete and recreate immutable StatefulSet).
2. **Chain 2 (`report-api`):**
   - **2A:** Match `report-api` ConfigMap volume `items[].key` (`report.json`) to `report-config`.
   - **2B:** Increase `reportApi.ingress.proxyReadTimeout` from `"1"` to `"10"` (≥ `"5"`).
3. **Chain 3 (`ingest-lb`):**
   - **3A:** Remove `service.beta.kubernetes.io/azure-load-balancer-internal: "true"` from `ingest-lb-svc` to obtain a public Azure LB IP.
   - **3B:** Change `ingestLb.service.targetPort` from `9090` to `8080`.
4. **Chain 4 (`archive-worker`):**
   - **4A:** Fix `archive-worker` toleration `effect` from `NoExecute` to `NoSchedule` (keep the node taint).
   - **4B:** Change `archive-pvc` `storageClassName` from `managed-csi-ultra` to `managed-csi` (delete and recreate immutable PVC).
   - **4C:** Mount an `emptyDir` volume at `/tmp` while keeping `readOnlyRootFilesystem: true` and `runAsNonRoot: true`.
5. **Chain 5 (`rbac-scanner` & RBAC From Scratch):**
   - **5A:** Lower `rbacScanner.resources.limits.cpu` from `400m` to `150m` to fit inside `audit-quota` (`limits.cpu: 200m`).
   - **5B:** Apply least-privilege RBAC (`Role` + `RoleBinding` in `ko-data` for `services` and `configmaps`, `ClusterRole` + `ClusterRoleBinding` for `storage.k8s.io/storageclasses`) as shown in `solution/rbac-solution.yaml`.
