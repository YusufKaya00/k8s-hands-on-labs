# Solution — k8-troubleshoot-57 (ValkyrMesh v1.0 — AKS)

- [🇹🇷 Türkçe](#-türkçe)
- [🇬🇧 English](#-english)

---

## 🇹🇷 Türkçe — 5 Zincir / 12 Kök Neden (6 Network/Cloud + 6 Service/Obje/Güvenlik)

1. **Chain 1 (`edge-router` → `compute-svc` → `compute-engine` — `vm-edge` → `vm-core`):**
   - **1A (`templates/10-edge-compute.yaml` — `dnsPolicy: Default` Tuzağı — Network/DNS):** `edge-router` Pod şablonunda `dnsPolicy: Default` tanımlıdır; bu ayar Kubernetes CoreDNS'i **değil**, node'un host DNS'ini (`168.63.129.16`) miras alır ve `compute-svc.vm-core.svc.cluster.local` çözümlenemez. `dnsPolicy: ClusterFirst` yapılmalı (veya alan kaldırılmalı).
   - **1B (`templates/10-edge-compute.yaml` — `NetworkPolicy` `ipBlock.except` + CoreDNS `53` — Network):** `edge-egress-netpol` iki katmanlı engel taşır: (i) `kube-system` CoreDNS (`UDP/TCP 53`) egress kuralı eksiktir; (ii) `ipBlock` kuralındaki `except: [10.224.0.0/12]` AKS Azure CNI Pod CIDR'ını dışladığı için `compute-engine:8080` paketlerini düşürür. `vm-core` (`app: compute-engine`, TCP `8080`) ve `kube-system` (`UDP/TCP 53`) için daraltılmış `egress.to` kuralları yazılmalı (`NetworkPolicy` silinmemeli).
   - **1C (`values.yaml` — `internalTrafficPolicy: Local` + `podAntiAffinity` Çelişkisi — Network/Service):** `compute-engine`, `podAntiAffinity` ile `edge-router`'ın bulunmadığı diğer node'a sabitlenmiştir (Zero-Cheat: korunmalı). Ancak `computeEngine.service.internalTrafficPolicy: Local` olduğu için `edge-router`'ın bulunduğu node'da yerel endpoint yoktur ve `kube-proxy` trafiği düşürür. `internalTrafficPolicy: Cluster` yapılmalı.

2. **Chain 2 (`token-gateway` — `vm-edge`):**
   - **2A (`templates/20-token-gateway.yaml` — Native Sidecar `restartPolicy: Always` Eksikliği — Obje):** `signer-sidecar` (`127.0.0.1:9091`) `initContainers` altında uzun ömürlü HTTP sunucusu olarak çalışır ancak `restartPolicy: Always` unutulduğu için Kubernetes onun bitmesini sonsuza kadar bekler (`Init:0/1`) ve ana `token-gateway` konteyneri başlamaz. `initContainers[0]` içine `restartPolicy: Always` (ve isteğe bağlı `startupProbe`) eklenmeli.
   - **2B (`values.yaml` — Ingress `whitelist-source-range` — Network/Ingress):** `tokenGateway.ingress.whitelistSourceRange: "198.51.100.0/24"` (RFC 5737 test bloğu) nedeniyle `token-ingress` harici isteklere `403 Forbidden` döner. `whitelistSourceRange: ""` yapılmalı (veya annotation kaldırılmalı).

3. **Chain 3 (`valkyr-gw` → `billing-route` → `billing-svc` — Gateway API, `vm-edge` → `vm-core`):**
   - **3A (`templates/30-gateway-billing.yaml` — `HTTPRoute` `parentRefs.sectionName` — Cloud/Network):** `valkyr-gw` Gateway listener adı `http-gw`'dir, ancak `billing-route` üzerinde `parentRefs[0].sectionName: http` yazılıdır (`Accepted: False`, `Reason: NoMatchingParent`). `sectionName: http-gw` yapılmalı.
   - **3B (`templates/30-gateway-billing.yaml` — Cross-Namespace `ReferenceGrant` — Cloud/Network):** `vm-core` içindeki `allow-edge-to-billing` `ReferenceGrant` kaynağı `from[0].namespace: vm-ops` izni verir, oysa `billing-route` `vm-edge` namespace'indedir (`ResolvedRefs: False`, `Reason: RefNotPermitted`). `from[0].namespace: vm-edge` yapılmalı.

4. **Chain 4 (`feed-sync`, `legacy-feed-svc`, `quorum-node` — `vm-data`):**
   - **4A (`templates/40-data-plane.yaml` + `values.yaml` — Selector'sız Service + Manuel `EndpointSlice` — Network/Service):** `legacy-feed-svc` selector'sızdır (Zero-Cheat: korunmalı). Manuel `legacy-feed-slice` `EndpointSlice` nesnesinde üç hata vardır: (i) `metadata.labels["kubernetes.io/service-name"]` `legacy-feed` yerine `legacy-feed-svc` olmalı; (ii) `endpoints[0].addresses[0]` eski `10.224.0.250` yerine canlı `legacy-feed` Pod IP'si olmalı; (iii) `endpoints[0].conditions.ready: true` yapılmalı.
   - **4B (`values.yaml` — Headless Service `publishNotReadyAddresses` Bootstrap Deadlock'u — Network/Obje):** `quorum-node-0` ve `quorum-node-1` Ready olmadan önce birbirini headless DNS üzerinden doğrulamak zorundadır (`podManagementPolicy: Parallel`). `quorum-headless` üzerinde `publishNotReadyAddresses: false` olduğu için CoreDNS NotReady podların A kaydını yayınlamaz (`NXDOMAIN`, iki pod da `0/1 NotReady` kilitlenir). `quorumCluster.headlessService.publishNotReadyAddresses: true` yapılmalı.
   - **4C (`templates/40-data-plane.yaml` — PodSecurity Admission `restricted` — Obje/Güvenlik):** `vm-data` namespace'inde `pod-security.kubernetes.io/enforce: restricted` aktiftir (Zero-Cheat: korunmalı). `feed-sync` Pod/Container şablonunda `restricted` güvenlik bağlamı eksik olduğundan `ReplicaSet` `FailedCreate` yer. Pod `securityContext` (`runAsNonRoot: true`, `runAsUser: 1000`, `runAsGroup: 1000`, `seccompProfile.type: RuntimeDefault`) ve Container `securityContext` (`allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`) eklenmeli.

5. **Chain 5 (`mesh-auditor` & Sıfırdan RBAC — `vm-ops`):**
   - **5A (`templates/50-mesh-auditor.yaml` — `ValidatingAdmissionPolicy` CEL Governance — Obje/Güvenlik):** `require-ops-governance` `ValidatingAdmissionPolicy` (binding: `vm-ops`) tüm podlarda `owner=platform-sre` etiketini ve container `securityContext.runAsNonRoot: true` ayarını zorunlu kılar (Zero-Cheat: silinmemeli). `mesh-auditor` pod template'ine `owner: platform-sre` etiketi ve `runAsNonRoot: true` eklenmeli.
   - **5B (Sıfırdan RBAC — Obje/Güvenlik):** `auditor-sa` (`vm-ops`) için en az yetki ilkesiyle `solution/rbac-solution.yaml` uygulanmalı:
     - `vm-edge` içinde `Role` + `RoleBinding`: `gateway.networking.k8s.io` → `gateways`, `httproutes` (`get`, `list`).
     - `vm-data` içinde `Role` + `RoleBinding`: `discovery.k8s.io` → `endpointslices` (`get`, `list`).
     - Küme genelinde `ClusterRole` + `ClusterRoleBinding`: `gateway.networking.k8s.io` → `gatewayclasses` (`get`, `list`).

### Hızlı Referans Uygulama
```bash
cp solution/templates/*.yaml helm/valkyrmesh/templates/
FEED_IP="$(kubectl get pod -n vm-data -l app=legacy-feed -o jsonpath='{.items[0].status.podIP}')"
helm upgrade --install valkyrmesh ./helm/valkyrmesh \
  -f ./solution/values-solution.yaml \
  --set legacyFeed.endpointIp="$FEED_IP"
kubectl apply -f ./solution/rbac-solution.yaml
./check.sh
```

---

## 🇬🇧 English — 5 Chains / 12 Root Causes (6 Network/Cloud + 6 Service/Objects/Security)

1. **Chain 1 (`edge-router` → `compute-svc` → `compute-engine`):**
   - **1A:** Change `edge-router` `dnsPolicy` from `Default` (host DNS) to `ClusterFirst`.
   - **1B:** Fix `edge-egress-netpol`: remove the `ipBlock.except: [10.224.0.0/12]` block (or replace with narrow `vm-core`/`compute-engine:8080` selector) and add `kube-system` `UDP/TCP 53` egress.
   - **1C:** Change `computeEngine.service.internalTrafficPolicy` from `Local` to `Cluster` (keep `podAntiAffinity` on `compute-engine`).
2. **Chain 2 (`token-gateway`):**
   - **2A:** Add `restartPolicy: Always` (and optionally `startupProbe`) to `signer-sidecar` inside `initContainers` so Kubernetes runs it as a native sidecar instead of blocking at `Init:0/1`.
   - **2B:** Clear `tokenGateway.ingress.whitelistSourceRange` (from `"198.51.100.0/24"` to `""`) to fix `403 Forbidden`.
3. **Chain 3 (`valkyr-gw` → `billing-route` → `billing-svc`):**
   - **3A:** Change `billing-route` `parentRefs[0].sectionName` from `http` to `http-gw`.
   - **3B:** Change `allow-edge-to-billing` `ReferenceGrant` (`vm-core`) `from[0].namespace` from `vm-ops` to `vm-edge`.
4. **Chain 4 (`feed-sync`, `legacy-feed-svc`, `quorum-node`):**
   - **4A:** Fix manual `EndpointSlice` `legacy-feed-slice`: set label `kubernetes.io/service-name: legacy-feed-svc`, live `legacy-feed` Pod IP, and `conditions.ready: true` (keep `legacy-feed-svc` selectorless).
   - **4B:** Set `quorumCluster.headlessService.publishNotReadyAddresses: true` to break the `quorum-node` peer DNS bootstrap deadlock.
   - **4C:** Add PodSecurity `restricted`-compliant `securityContext` (`runAsNonRoot: true`, `runAsUser: 1000`, `seccompProfile.type: RuntimeDefault`, `allowPrivilegeEscalation: false`, `capabilities.drop: ["ALL"]`) to `feed-sync` while preserving `vm-data`'s `enforce: restricted` label.
5. **Chain 5 (`mesh-auditor` & RBAC From Scratch):**
   - **5A:** Satisfy `require-ops-governance` `ValidatingAdmissionPolicy` by adding label `owner: platform-sre` and `securityContext.runAsNonRoot: true` to `mesh-auditor` (do not delete the policy/binding).
   - **5B:** Apply least-privilege RBAC (`solution/rbac-solution.yaml`) for `auditor-sa`: `vm-edge` `Role`+`RoleBinding` (`gateway.networking.k8s.io`: `gateways`, `httproutes`), `vm-data` `Role`+`RoleBinding` (`discovery.k8s.io`: `endpointslices`), and `ClusterRole`+`ClusterRoleBinding` (`gateway.networking.k8s.io`: `gatewayclasses`).
