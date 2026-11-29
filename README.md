# Gopeed Helm Chart

Helm chart for [Gopeed](https://gopeed.com), the open-source download manager. It runs the official `liwei2633/gopeed` image as a **StatefulSet**.

- Web UI on port 9999
- Per-pod storage via `volumeClaimTemplates`, or a static NFS PersistentVolume (`/app/storage`)
- Downloads volume as a dynamic PVC, an existing claim, or a static **NFS PersistentVolume**
- App settings (download dir, protocols, proxy, webhooks, categories, ...) applied by a post-install/post-upgrade Job
- Extensions installed from Git URLs by that same Job

## Prerequisites

- Kubernetes 1.21+
- Helm 3.6+
- Permission to create a cluster-scoped PersistentVolume when `persistence.downloads.type` is `nfs`
- The cluster can pull `python:3.12-alpine` if the configure Job is enabled (it is by default)
- Gateway API CRDs (`gateway.networking.k8s.io/v1`) if `httpRoute.enabled` is true

## Install

From the Helm repository:

```bash
helm repo add gopeed https://karurosuma.github.io/helm-gopeed
helm repo update
helm install gopeed gopeed/gopeed -n media --create-namespace
```

From this Git checkout (chart source on `main`):

```bash
helm install gopeed . -n media --create-namespace
```

```bash
kubectl -n media port-forward svc/gopeed 9999:9999
```

Open `http://127.0.0.1:9999`.

Set a password before exposing the Service:

```yaml
server:
  username: admin
  password: change-me
  apiToken: change-me-too
```

Password and token are stored in a Secret and injected as `GOPEED_PASSWORD` / `GOPEED_APITOKEN`. Do not put quotes around them when using `--set`.

## Gateway API HTTPRoute

Requires a Gateway that accepts routes from this namespace. `backendRefs` always target this release's Service port. An empty `rules` list becomes one `PathPrefix` `/` match.

```yaml
httpRoute:
  enabled: true
  parentRefs:
    - name: envoy
      namespace: envoy-gateway-system
      sectionName: https
  hostnames:
    - gopeed.example.com
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /
      filters:
        - type: RequestHeaderModifier
          requestHeaderModifier:
            set:
              - name: X-Forwarded-Prefix
                value: /
```

`filters`, `timeouts`, and `sessionPersistence` on each rule are copied through as Gateway API fields. `ingress` and `httpRoute` can both be enabled.

## Downloads on NFS

```yaml
persistence:
  downloads:
    enabled: true
    type: nfs
    size: 200Gi
    nfs:
      server: nfs.lan
      path: /export/gopeed
      accessMode: ReadWriteMany
      reclaimPolicy: Retain
      mountOptions:
        - nfsvers=4.1
```

This creates a PersistentVolume (`nfs`) and a claim bound to it with `storageClassName: ""`. The NFS export must allow the node IPs to write. The image entrypoint `chown`s `/app` as root; root-squash exports can reject that. Either disable root squash for this export or set `env.PUID` / `env.PGID` to a uid the export already maps.

`type: pvc` (the default) creates only a claim and uses the cluster's default StorageClass. `existingClaim` mounts a claim you already created and does not render a PV.

## Storage on NFS

`/app/storage` holds the Gopeed database. The same static-PV pattern is available here. With `type: nfs` the chart does **not** use `volumeClaimTemplates`; it creates a PersistentVolume and a claim, then mounts that claim.

```yaml
persistence:
  storage:
    enabled: true
    type: nfs
    size: 1Gi
    nfs:
      server: nfs.lan
      path: /export/gopeed/storage
      accessMode: ReadWriteMany
      reclaimPolicy: Retain
      mountOptions:
        - nfsvers=4.1
```

`type: nfs` cannot be combined with `existingClaim`. Switching an already-installed release from `volumeClaimTemplates` to NFS is not an in-place change: the StatefulSet template is immutable. Uninstall, or delete and recreate the StatefulSet, after the database files are on the NFS export.

## App settings

`download` is a `DownloaderStoreConfig`. After the pod is ready the chart GETs `/api/v1/config`, deep-merges these values, and PUTs the result. Keys you leave empty are not sent, so they do not wipe settings made in the UI.

```yaml
download:
  downloadDir: /app/Downloads
  maxRunning: 4
  autoStartTasks: true
  protocol:
    http:
      connections: 16
      userAgent: "Gopeed"
      maxRetries: 5
    bt:
      listenPort: 6881
      autoUpdateTrackers: true
      seedRatio: 1.5
      disableDht: false
    hls:
      segmentConnections: 8
  proxy:
    enable: true
    scheme: socks5
    host: "10.0.0.5:1080"
  webhook:
    enable: true
    urls:
      - http://hooks.example/gopeed
  archive:
    autoExtract: true
    deleteAfterExtract: false
  categories:
    - name: Video
      path: /app/Downloads/video
      extensions: ["mkv", "mp4"]
  # Any other DownloaderStoreConfig field, merged last:
  config: {}
```

Protocol fields match the app: HTTP `connections`, `userAgent`, `useServerCtime`, `maxRetries`; BitTorrent `listenPort`, `trackerSubscribeUrls`, `autoUpdateTrackers`, `customTrackers`, `seedKeep`, `seedRatio`, `seedTime`, `disableDht`, `disablePex`; HLS `segmentConnections`, `maxRetries`, `timeoutSeconds`, `prefetchContentLength`.

If `whiteDownloadDirs` is non-empty, include every directory tasks may write to (the whitelist rejects everything else):

```yaml
server:
  whiteDownloadDirs:
    - /app/Downloads
    - /app/Downloads/*
```

BitTorrent incoming peers need the listen port reachable. Set `download.protocol.bt.listenPort` and:

```yaml
btService:
  enabled: true
  type: NodePort
  port: 6881
  nodePort: 30881
```

TCP and UDP both use that nodePort. The container listen port must be the same number. `nodePort` must be inside the cluster NodePort range, `30000-32767` by default. A port outside that range, such as `62082`, needs `hostNetwork: true` and `btService.enabled: false`. The pod then binds the listen port on the node directly.

```yaml
hostNetwork: true
btService:
  enabled: false
download:
  protocol:
    bt:
      listenPort: 62082
```

With `hostNetwork`, set `replicaCount: 1`. Two pods cannot bind the same host port. `dnsPolicy` defaults to `ClusterFirstWithHostNet` so the configure Job can still reach the Service.

## Extensions

Extensions are installed with `POST /api/v1/extensions` (`url`, `devMode`). A monorepo subdirectory is sent as the `#directory` fragment Gopeed expects. Settings are `PUT /api/v1/extensions/{identity}/settings` as `{"settings": {...}}`.

```yaml
extensions:
  - name: github-release
    url: https://github.com/GopeedLab/gopeed-extension-samples
    directory: github-release-sample
    devMode: false
    # optional, used to update settings when the extension is already installed
    identity: ""
    settings:
      token: ""
extensionsFailOnError: true
```

Already-installed extensions (same Git URL, ignoring a trailing `.git`) are left in place. Set `identity` if you still want settings applied in that case and the list API does not return a match.

The Job image does not need `git`. Gopeed clones with its built-in Git client, so the Gopeed pod must reach the Git host.

```bash
kubectl -n media logs job/gopeed-configure
```

Disable the Job with `configureJob.enabled: false`. Download settings and extensions are then not applied.

## Workload

| Volume | Mount | Backing |
| --- | --- | --- |
| `storage` | `/app/storage` | volumeClaimTemplate, NFS PV, existing claim, or emptyDir |
| `downloads` | `/app/Downloads` | PVC, NFS PV, existing claim, or emptyDir |

`volumeClaimTemplates` cannot be changed after install. Keep `replicaCount: 1` unless you intend separate Gopeed instances. Replicas do not share the database; an NFS downloads volume is the only shared disk. NFS storage is one claim for the release, not one per pod.

## Uninstall

```bash
helm uninstall gopeed -n media
```

The NFS volume's reclaim policy is `Retain`. Helm deletes the PersistentVolume object; files on the NFS server stay. Claims created by `volumeClaimTemplates` are kept by Kubernetes after the StatefulSet is deleted. Delete those PVCs yourself if you want the disks released.

## Values

| Key | Default | Purpose |
| --- | --- | --- |
| `replicaCount` | `1` | StatefulSet replicas |
| `image.repository` / `image.tag` | `liwei2633/gopeed` / `latest` | App image |
| `server.address` / `server.port` | `0.0.0.0` / `9999` | Bind address |
| `server.username` / `server.password` / `server.apiToken` | empty | Basic auth and `X-Api-Token` |
| `server.whiteDownloadDirs` | `[]` | Download path whitelist |
| `server.extraEnv` | `{}` | Extra environment variables |
| `env.PUID` / `env.PGID` / `env.UMASK` | `0` / `0` / `022` | Entrypoint user |
| `download.*` | download dir only | Merged into the live config |
| `extensions` | `[]` | Git extensions to install |
| `extensionsFailOnError` | `true` | Fail the Job when install fails |
| `configureJob.enabled` | `true` | Run the settings/extension Job |
| `persistence.downloads.type` | `pvc` | `pvc`, `nfs`, or use `existingClaim` |
| `persistence.downloads.nfs.server` / `path` | empty | NFS server and export |
| `persistence.storage.size` | `1Gi` | Config claim size |
| `persistence.storage.type` | `pvc` | `pvc` (volumeClaimTemplate), `nfs`, or `existingClaim` |
| `persistence.storage.nfs.server` / `path` | empty | NFS server and export for `/app/storage` |
| `btService.enabled` | `false` | Extra Service for the BT listen port |
| `ingress.enabled` | `false` | Ingress for the web UI |
| `httpRoute.enabled` | `false` | Gateway API HTTPRoute for the web UI |
| `httpRoute.parentRefs` | `[]` | Gateways this route attaches to |
| `hostNetwork` | `false` | Bind ports on the node; use for a listen port outside the NodePort range |
