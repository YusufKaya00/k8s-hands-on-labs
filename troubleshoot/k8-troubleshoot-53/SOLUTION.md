# Solution — k8-troubleshoot-53 (NovaRelay v1.0 — AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe — 5 Zincir / 11 Kök Neden (5 Network/Cloud + 6 Genel Obje/Güvenlik)

1. **Chain 1 (`orders-api` → `pricing-svc` — `nr-edge` → `nr-core`):**
   - **1A (`templates/10-orders-pricing.yaml` — Ingress `host`):** `orders-ingress` üzerinde `host: novarelay.internal` sabitlidir; `novarelay.local` (`{{ .Values.global.ingressHost }}`) yapılmalı.
   - **1B (`templates/10-orders-pricing.yaml` — Egress `NetworkPolicy` portu):** `orders-egress-netpol` DNS (`53`) çıkışına izin verir ama `nr-core` hedefine `port: 9090` açar. `port: 8080` yapılmalı.
   - **1C (`templates/10-orders-pricing.yaml` — Service `selector`):** `pricing-svc` `{ app: pricing-api, track: stable }` arar; pod ise `track: canary` etiketlidir (Endpoints boş). `track: canary` (veya yalnızca `app: pricing-api`) yapılmalı.

2. **Chain 2 (`upload-api` — `nr-edge`):**
   - **2A (`templates/20-upload-secret.yaml` — `secretKeyRef.key`):** `upload-api` `upload-secret` içinden `key: TOKEN` okur, ancak Secret'taki anahtar `UPLOAD_TOKEN` (`CreateContainerConfigError`). `key: UPLOAD_TOKEN` yapılmalı.
   - **2B (`values.yaml` — Ingress `proxy-body-size`):** `uploadApi.ingress.proxyBodySize: "128k"` olduğu için `512KB` POST isteği `413 Request Entity Too Large` döner. `"2m"` (≥ `1m`) yapılmalı.

3. **Chain 3 (`telemetry-lb` LoadBalancer — `nr-core`):**
   - **3A (`values.yaml` — `livenessProbe` portu):** `telemetryLb.probes.liveness.port: 8081` tanımlı, uygulama `8080` dinlediği için sürekli yeniden başlar. `8080` yapılmalı.
   - **3B (`templates/30-telemetry-lb.yaml` — Named `targetPort`):** `telemetry-lb-svc` `targetPort: web` hedefler, oysa container port adı `http` (`8080`). `targetPort: http` (veya `8080`) yapılmalı.

4. **Chain 4 (`ledger-compactor` — `nr-jobs`):**
   - **4A (`values.yaml` — `LimitRange` `max.memory`):** `jobs-limitrange` maksimum `192Mi` bellek izin verirken `ledgerCompactor.resources.limits.memory: 256Mi` (`FailedCreate`). `limits.memory: 160Mi`, `requests.memory: 96Mi` yapılmalı.
   - **4B (`values.yaml` — Azure Disk `AccessMode`):** `compactor-pvc` `managed-csi` üzerinde `ReadWriteMany` ister (`Pending`). `ReadWriteOnce` yapılıp PVC silinip yeniden oluşturulmalı (`kubectl delete pvc compactor-pvc -n nr-jobs`).

5. **Chain 5 (`policy-auditor` & Sıfırdan RBAC — `nr-sec`):**
   - **5A (`templates/50-policy-auditor.yaml` — `automountServiceAccountToken`):** `auditor-sa` üzerinde `automountServiceAccountToken: false` olduğu için `/var/run/secrets/kubernetes.io/serviceaccount/token` bağlanmaz. `true` yapılmalı (ve pod yeniden başlatılmalı).
   - **5B (Sıfırdan RBAC):** `auditor-sa` (`nr-sec`) için `nr-core` içinde `apps`/`deployments` (`get`, `list`) veren `Role` + `RoleBinding` ve cluster genelinde `namespaces` (`get`, `list`) veren `ClusterRole` + `ClusterRoleBinding` oluşturulmalı:

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: nr-core-deploy-auditor
  namespace: nr-core
rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: nr-core-deploy-auditor-rb
  namespace: nr-core
subjects:
  - kind: ServiceAccount
    name: auditor-sa
    namespace: nr-sec
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: nr-core-deploy-auditor
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: nr-ns-auditor-cr
rules:
  - apiGroups: [""]
    resources: ["namespaces"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: nr-ns-auditor-crb
subjects:
  - kind: ServiceAccount
    name: auditor-sa
    namespace: nr-sec
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: nr-ns-auditor-cr
```

---

## 🇬🇧 English — 5 Chains / 11 Root Causes

1. **Chain 1:** Fix `orders-ingress` host to `novarelay.local`, update `orders-egress-netpol` `nr-core` port to `8080`, and match `pricing-svc` selector (`track: canary`).
2. **Chain 2:** Fix `upload-api` `secretKeyRef.key: UPLOAD_TOKEN` and increase `upload-ingress` `proxy-body-size` to `"2m"`.
3. **Chain 3:** Fix `telemetry-lb` `livenessProbe` port to `8080` and `telemetry-lb-svc` `targetPort` to `http` (`8080`).
4. **Chain 4:** Lower `ledger-compactor` `limits.memory` to `<= 192Mi` (`160Mi`) within `jobs-limitrange`, and recreate `compactor-pvc` with `ReadWriteOnce`.
5. **Chain 5:** Set `automountServiceAccountToken: true` on `auditor-sa` (restart pod) and author `Role`/`RoleBinding` (`nr-core` `apps/deployments`) + `ClusterRole`/`ClusterRoleBinding` (`namespaces`) for `auditor-sa` in `nr-sec`.
