{{/*
Expand the name of the chart.
*/}}
{{- define "gopeed.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" }}
{{- end }}

{{/*
Create a default fully qualified app name.
*/}}
{{- define "gopeed.fullname" -}}
{{- if .Values.fullnameOverride }}
{{- .Values.fullnameOverride | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- $name := default .Chart.Name .Values.nameOverride }}
{{- if contains $name .Release.Name }}
{{- .Release.Name | trunc 63 | trimSuffix "-" }}
{{- else }}
{{- printf "%s-%s" .Release.Name $name | trunc 63 | trimSuffix "-" }}
{{- end }}
{{- end }}
{{- end }}

{{- define "gopeed.chart" -}}
{{- printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "gopeed.labels" -}}
helm.sh/chart: {{ include "gopeed.chart" . }}
{{ include "gopeed.selectorLabels" . }}
{{- if .Chart.AppVersion }}
app.kubernetes.io/version: {{ .Chart.AppVersion | quote }}
{{- end }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
{{- end }}

{{- define "gopeed.selectorLabels" -}}
app.kubernetes.io/name: {{ include "gopeed.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end }}

{{- define "gopeed.serviceAccountName" -}}
{{- if .Values.serviceAccount.create }}
{{- default (include "gopeed.fullname" .) .Values.serviceAccount.name }}
{{- else }}
{{- default "default" .Values.serviceAccount.name }}
{{- end }}
{{- end }}

{{- define "gopeed.headlessName" -}}
{{- printf "%s-headless" (include "gopeed.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "gopeed.secretName" -}}
{{- printf "%s-auth" (include "gopeed.fullname" .) | trunc 63 | trimSuffix "-" }}
{{- end }}

{{- define "gopeed.server.address" -}}
{{- .Values.server.address | default .Values.env.GOPEED_ADDRESS | default "0.0.0.0" }}
{{- end }}

{{- define "gopeed.server.port" -}}
{{- .Values.server.port | default .Values.env.GOPEED_PORT | default 9999 }}
{{- end }}

{{- define "gopeed.server.username" -}}
{{- .Values.server.username | default .Values.env.GOPEED_USERNAME | default "" }}
{{- end }}

{{- define "gopeed.server.password" -}}
{{- .Values.server.password | default .Values.env.GOPEED_PASSWORD | default "" }}
{{- end }}

{{- define "gopeed.server.apiToken" -}}
{{- .Values.server.apiToken | default .Values.env.GOPEED_APITOKEN | default "" }}
{{- end }}

{{- define "gopeed.auth.enabled" -}}
{{- if or (include "gopeed.server.password" .) (include "gopeed.server.apiToken" .) (include "gopeed.server.username" .) -}}
true
{{- end -}}
{{- end }}

{{- define "gopeed.downloads.claimName" -}}
{{- if .Values.persistence.downloads.existingClaim -}}
{{- .Values.persistence.downloads.existingClaim -}}
{{- else -}}
{{- printf "%s-downloads" (include "gopeed.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end }}

{{- define "gopeed.downloads.pvName" -}}
{{- if .Values.persistence.downloads.nfs.volumeName -}}
{{- .Values.persistence.downloads.nfs.volumeName | trunc 253 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s-downloads" .Release.Namespace (include "gopeed.fullname" .) | trunc 253 | trimSuffix "-" -}}
{{- end -}}
{{- end }}

{{- define "gopeed.storage.claimName" -}}
{{- if .Values.persistence.storage.existingClaim -}}
{{- .Values.persistence.storage.existingClaim -}}
{{- else -}}
{{- printf "%s-storage" (include "gopeed.fullname" .) | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end }}

{{- define "gopeed.storage.pvName" -}}
{{- if .Values.persistence.storage.nfs.volumeName -}}
{{- .Values.persistence.storage.nfs.volumeName | trunc 253 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s-storage" .Release.Namespace (include "gopeed.fullname" .) | trunc 253 | trimSuffix "-" -}}
{{- end -}}
{{- end }}

{{- define "gopeed.bt.listenPort" -}}
{{- $bt := dict -}}
{{- if and .Values.download .Values.download.protocol .Values.download.protocol.bt -}}
{{- $bt = .Values.download.protocol.bt -}}
{{- end -}}
{{- $fromProtocol := $bt.listenPort | default 0 -}}
{{- if gt (int $fromProtocol) 0 -}}
{{- int $fromProtocol -}}
{{- else if .Values.btService.enabled -}}
{{- int .Values.btService.port -}}
{{- else -}}
0
{{- end -}}
{{- end }}

{{/*
JSON DownloaderStoreConfig derived from .Values.download.
Empty object "{}" means nothing to apply.
*/}}
{{- define "gopeed.downloadConfig" -}}
{{- $root := .Values.download | default dict -}}
{{- $dl := dict -}}
{{- if $root.downloadDir -}}
{{- $_ := set $dl "downloadDir" $root.downloadDir -}}
{{- end -}}
{{- if $root.maxRunning -}}
{{- $_ := set $dl "maxRunning" (int $root.maxRunning) -}}
{{- end -}}
{{- if and (hasKey $root "autoStartTasks") (not (kindIs "invalid" (index $root "autoStartTasks"))) -}}
{{- $_ := set $dl "autoStartTasks" (index $root "autoStartTasks") -}}
{{- end -}}
{{- if and (hasKey $root "autoDeleteMissingFileTasks") (not (kindIs "invalid" (index $root "autoDeleteMissingFileTasks"))) -}}
{{- $_ := set $dl "autoDeleteMissingFileTasks" (index $root "autoDeleteMissingFileTasks") -}}
{{- end -}}
{{- if and (hasKey $root "autoCategorize") (not (kindIs "invalid" (index $root "autoCategorize"))) -}}
{{- $_ := set $dl "autoCategorize" (index $root "autoCategorize") -}}
{{- end -}}
{{- $pc := dict -}}
{{- range $name, $cfg := ($root.protocol | default dict) -}}
{{- if $cfg -}}
{{- $_ := set $pc $name $cfg -}}
{{- end -}}
{{- end -}}
{{- $listen := include "gopeed.bt.listenPort" . | int -}}
{{- if gt $listen 0 -}}
{{- $bt := index $pc "bt" | default dict -}}
{{- $_ := set $bt "listenPort" $listen -}}
{{- $_ := set $pc "bt" $bt -}}
{{- end -}}
{{- if $pc -}}
{{- $_ := set $dl "protocolConfig" $pc -}}
{{- end -}}
{{- if $root.proxy -}}
{{- $_ := set $dl "proxy" $root.proxy -}}
{{- end -}}
{{- if $root.webhook -}}
{{- $_ := set $dl "webhook" $root.webhook -}}
{{- end -}}
{{- if $root.script -}}
{{- $_ := set $dl "script" $root.script -}}
{{- end -}}
{{- if $root.autoTorrent -}}
{{- $_ := set $dl "autoTorrent" $root.autoTorrent -}}
{{- end -}}
{{- if $root.archive -}}
{{- $_ := set $dl "archive" $root.archive -}}
{{- end -}}
{{- if $root.githubMirror -}}
{{- $_ := set $dl "githubMirror" $root.githubMirror -}}
{{- end -}}
{{- if $root.categories -}}
{{- $_ := set $dl "categories" $root.categories -}}
{{- end -}}
{{- if $root.extra -}}
{{- $_ := set $dl "extra" $root.extra -}}
{{- end -}}
{{- if $root.config -}}
{{- $dl = mergeOverwrite (deepCopy $dl) $root.config -}}
{{- end -}}
{{- $dl | toJson -}}
{{- end }}

{{- define "gopeed.configure.enabled" -}}
{{- if and .Values.configureJob.enabled (or .Values.extensions (ne (include "gopeed.downloadConfig" .) "{}")) -}}
true
{{- end -}}
{{- end }}

{{- define "gopeed.extensionUrl" -}}
{{- $url := .url -}}
{{- if .directory -}}
{{- $url = printf "%s#%s" (trimSuffix "/" $url) (trimPrefix "/" .directory) -}}
{{- end -}}
{{- $url -}}
{{- end }}
