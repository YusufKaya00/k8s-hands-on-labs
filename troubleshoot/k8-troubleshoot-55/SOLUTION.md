# Solution — k8-troubleshoot-55 (OrionGate v1.0 — AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe — 5 Zincir / 12 Kök Neden (6 Network/Cloud + 6 Genel Obje/Güvenlik)

1. **Chain 1 (`checkout-api` → `pricing-alias` → `pricing-svc` — `og-edge` → `og-core`):**
   - **1A (`templates/10-checkout-pricing.yaml` — Ingress `pathType` — Network):** `checkout-ingress` üzerinde `path: /checkout` için `pathType: Exact` tanımlıdır; `/checkout/quote` isteği `404 Not Found` döner. `pathType: Prefix` yapılmalı.
   - **1B (`templates/10-checkout-pricing.yaml` — `ExternalName` FQDN — Network):** `pricing-alias` Service'i `pricing-svc.og-jobs.svc.cluster.local` adresine yönlenir, oysa `pricing-svc` `og-core` namespace'indedir (`NXDOMAIN` / `502`). `pricing-svc.og-core.svc.cluster.local` (`{{ .Values.namespaces.core }}`) yapılmalı.
   - **1C (`templates/10-checkout-pricing.yaml` — `NetworkPolicy` AND Seçici — Network):** `pricing-ingress-netpol` aynı `from` öğesinde `namespaceSelector` (`og-edge`) ile `podSelector` (`app: checkout-gateway`) kurallarını VE (AND) ile birleştirir; ancak çağıran pod etiketi `app: checkout-api`'dir (zaman aşımı / `502`). `podSelector.matchLabels.app: checkout-api` yapılmalı (`NetworkPolicy` ve `from` kısıtlaması silinmemeli).

2. **Chain 2 (`webhook-api` — `og-edge`):**
   - **2A (`templates/20-webhook-api.yaml` — Ingress `force-ssl-redirect` — Network):** `webhook-ingress` (`hooks.oriongate.local`) üzerinde TLS yapılandırması yokken `nginx.ingress.kubernetes.io/force-ssl-redirect: "true"` tanımlıdır (`308 Permanent Redirect`). Annotation kaldırılmalı (veya `"false"` yapılmalı).
   - **2B (`values.yaml` — `livenessProbe` / `startupProbe` Isınma Bütçesi — Obje):** `webhook-api` başlangıçta 12 saniye kural seti yüklerken `livenessProbe` (`initialDelaySeconds: 2`, `periodSeconds: 2`, `failureThreshold: 3` ≈ 6–8 sn) konteyneri dinlemeye geçmeden öldürür (`CrashLoopBackOff` / `503`). `startupProbe` eklenmeli (örn. `periodSeconds: 3`, `failureThreshold: 10`) veya `livenessProbe.initialDelaySeconds` ≥ `18` yapılmalı.

3. **Chain 3 (`stream-lb` Azure LoadBalancer — `og-core`):**
   - **3A (`templates/30-stream-lb.yaml` — Azure LB `loadBalancerSourceRanges` — Cloud/Network):** `stream-lb-svc` üzerinde `loadBalancerSourceRanges: ["198.51.100.0/24"]` tanımlı olduğu için AKS NSG harici istemciden gelen trafiği düşürür (`Connection timed out`). `loadBalancerSourceRanges` alanı kaldırılmalı (veya istemci CIDR'ına açılmalı).
   - **3B (`values.yaml` — Loopback `127.0.0.1` Bind — Network):** `streamLb.env.BIND_HOST: "127.0.0.1"` olduğu için sunucu yalnızca loopback arayüzünü dinler; kubelet `PodIP:8080` probe'u `Connection refused` alır, pod `0/1 NotReady` ve Service Endpoints boş kalır. `BIND_HOST: "0.0.0.0"` yapılmalı.

4. **Chain 4 (`ledger-sync` — `og-jobs`):**
   - **4A (`templates/40-ledger-sync.yaml` — `runAsNonRoot` + `runAsUser: 0` Çakışması — Obje/Güvenlik):** `ledger-sync` konteynerinde `runAsNonRoot: true` ile `runAsUser: 0` birlikte tanımlıdır (`CreateContainerConfigError`). `runAsNonRoot: true` korunarak `runAsUser: 1000` yapılmalı.
   - **4B (`values.yaml` — Azure Disk PVC `fsGroup` Eksikliği — Obje/Güvenlik):** Non-root UID `1000` ile çalışan konteyner `root:root` sahipliğindeki Azure Disk PVC (`/var/lib/ledger`) üzerine yazarken `PermissionError: Permission denied` alır. Pod `securityContext` altına `fsGroup: 1000` eklenmeli.
   - **4C (`values.yaml` — Cgroup `OOMKilled` (137) — Obje):** `ledger-sync` 48 MiB sıkıştırma tamponu ayırırken `limits.memory: 32Mi` olduğu için `OOMKilled` (`Exit Code: 137`) olur. `jobs-limitrange` (`max.memory: 256Mi`) içinde kalacak şekilde `requests.memory: 64Mi`, `limits.memory: 160Mi` yapılmalı.

5. **Chain 5 (`compliance-watcher` & Sıfırdan RBAC — `og-ops`):**
   - **5A (`templates/50-compliance-watcher.yaml` — `InitContainer` `emptyDir` `mountPath` Uyumsuzluğu — Obje):** `prepare-targets` init container'ı `work-dir` hacmini `/work` altına bağlayıp `/work/targets.json` yazar, ancak `compliance-watcher` ana konteyneri aynı hacmi `/opt/work` altına bağladığı için `FileNotFoundError` alır (`CrashLoopBackOff`). Ana konteyner `mountPath: /work` yapılmalı.
   - **5B (Sıfırdan RBAC — Obje/Güvenlik):** `watcher-sa` (`og-ops`) için `og-edge` içinde `networking.k8s.io/ingresses` ve `apps/deployments` (`get`, `list`) veren `Role` + `RoleBinding` ve küme genelinde `networking.k8s.io/ingressclasses` (`get`, `list`) veren `ClusterRole` + `ClusterRoleBinding` oluşturulmalı (`solution/rbac-solution.yaml`):

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: og-edge-compliance-reader
  namespace: og-edge
rules:
  - apiGroups: ["networking.k8s.io"]
    resources: ["ingresses"]
    verbs: ["get", "list"]
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: og-edge-compliance-reader-binding
  namespace: og-edge
subjects:
  - kind: ServiceAccount
    name: watcher-sa
    namespace: og-ops
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: og-edge-compliance-reader
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: og-ingressclass-reader
rules:
  - apiGroups: ["networking.k8s.io"]
    resources: ["ingressclasses"]
    verbs: ["get", "list"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: og-ingressclass-reader-binding
subjects:
  - kind: ServiceAccount
    name: watcher-sa
    namespace: og-ops
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: og-ingressclass-reader
```

### Hızlı Referans Uygulama
```bash
cp solution/templates/*.yaml helm/oriongate/templates/
helm upgrade --install oriongate ./helm/oriongate -f ./solution/values-solution.yaml
kubectl apply -f ./solution/rbac-solution.yaml
./check.sh
```

---

## 🇬🇧 English — 5 Chains / 12 Root Causes (6 Network/Cloud + 6 General Objects/Security)

1. **Chain 1 (`checkout-api` → `pricing-alias` → `pricing-svc`):**
   - **1A:** Change `checkout-ingress` `pathType` from `Exact` to `Prefix`.
   - **1B:** Fix `pricing-alias` `ExternalName` from `pricing-svc.og-jobs.svc.cluster.local` to `pricing-svc.og-core.svc.cluster.local`.
   - **1C:** Fix `pricing-ingress-netpol` `podSelector` from `app: checkout-gateway` to `app: checkout-api` (keep the NetworkPolicy and `ingress.from` restriction).
2. **Chain 2 (`webhook-api`):**
   - **2A:** Remove `nginx.ingress.kubernetes.io/force-ssl-redirect: "true"` from `webhook-ingress` (or set `"false"`).
   - **2B:** Add a `startupProbe` (e.g., `periodSeconds: 3`, `failureThreshold: 10`) or raise `livenessProbe.initialDelaySeconds` ≥ `18` to cover the 12s ruleset warmup.
3. **Chain 3 (`stream-lb`):**
   - **3A:** Remove `loadBalancerSourceRanges: ["198.51.100.0/24"]` from `stream-lb-svc` so AKS NSG permits external client traffic.
   - **3B:** Change `streamLb.env.BIND_HOST` from `"127.0.0.1"` to `"0.0.0.0"`.
4. **Chain 4 (`ledger-sync`):**
   - **4A:** Change `ledger-sync` container `runAsUser` from `0` to `1000` while keeping `runAsNonRoot: true`.
   - **4B:** Add `fsGroup: 1000` to `ledger-sync` Pod `securityContext` so UID `1000` can write to the Azure Disk PVC at `/var/lib/ledger`.
   - **4C:** Increase `ledgerSync.resources.limits.memory` from `32Mi` to `160Mi` (`requests.memory: 64Mi`) to fit the 48 MiB compaction buffer within `jobs-limitrange` (`max: 256Mi`).
5. **Chain 5 (`compliance-watcher` & RBAC From Scratch):**
   - **5A:** Change `compliance-watcher` main container `work-dir` `mountPath` from `/opt/work` to `/work` so it matches `prepare-targets`.
   - **5B:** Apply least-privilege RBAC (`Role` + `RoleBinding` in `og-edge` for `networking.k8s.io/ingresses` and `apps/deployments`; `ClusterRole` + `ClusterRoleBinding` for `networking.k8s.io/ingressclasses`) as shown in `solution/rbac-solution.yaml`.
