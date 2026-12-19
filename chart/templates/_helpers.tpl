{{/*
_helpers.tpl: named snippets the other templates `include`.
Files starting with "_" never render into Kubernetes objects themselves.
*/}}

{{/*
Base name for every object. Installed as release "quez", this is just
"quez". Any other release name gets "<release>-quez". Capped at 63
characters, the Kubernetes limit for names and label values.
*/}}
{{- define "quez.fullname" -}}
{{- if contains .Chart.Name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{/*
Labels shared by every object (minus the component, see below).
*/}}
{{- define "quez.labels" -}}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" }}
app.kubernetes.io/name: {{ .Chart.Name }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ include "quez.imageTag" . | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: quez
ganch.dev/stack: rails
{{- end -}}

{{/*
Selector labels: what a Deployment and its Service match pods on.
A Deployment's selector can never change after creation, so this set is
small and stable (no version!). Call with a dict:
  include "quez.selectorLabels" (dict "ctx" $ "component" "web")
*/}}
{{- define "quez.selectorLabels" -}}
app.kubernetes.io/name: {{ .ctx.Chart.Name }}
app.kubernetes.io/instance: {{ .ctx.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{/*
Full label set for one component: standard labels + component.
  include "quez.componentLabels" (dict "ctx" $ "component" "web")
*/}}
{{- define "quez.componentLabels" -}}
{{ include "quez.labels" .ctx }}
app.kubernetes.io/component: {{ .component }}
{{- end -}}

{{/*
Image tag: image.tag if set, otherwise the chart's appVersion.
*/}}
{{- define "quez.imageTag" -}}
{{- .Values.image.tag | default .Chart.AppVersion -}}
{{- end -}}

{{- define "quez.image" -}}
{{- printf "%s:%s" .Values.image.repository (include "quez.imageTag" .) -}}
{{- end -}}

{{/*
The public hostname. There is deliberately no default (this repo is
public), so rendering stops here with a clear message if node01 forgot it.
*/}}
{{- define "quez.host" -}}
{{- required "ingress.host must be set (node01 sets the real hostname; this public chart has no default)" .Values.ingress.host -}}
{{- end -}}

{{- define "quez.appHost" -}}
{{- printf "https://%s" (include "quez.host" .) -}}
{{- end -}}

{{/* Names shared between templates. */}}
{{- define "quez.configMapName" -}}{{ include "quez.fullname" . }}-env{{- end -}}
{{- define "quez.pvcName" -}}{{ include "quez.fullname" . }}-storage{{- end -}}

{{/*
Pod-level pieces shared by the Deployments and the migrate Job.
*/}}
{{- define "quez.podSecurityContext" -}}
{{- with .Values.podSecurityContext -}}
securityContext:
  {{- toYaml . | nindent 2 }}
{{- end }}
{{- end -}}

{{- define "quez.storageVolume" -}}
volumes:
  - name: storage
    persistentVolumeClaim:
      claimName: {{ include "quez.pvcName" . }}
{{- end -}}

{{- define "quez.storageMount" -}}
volumeMounts:
  - name: storage
    mountPath: {{ .Values.persistence.mountPath }}
{{- end -}}
