{{- define "cinema.name" -}}
{{- .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{- define "cinema.fullname" -}}
{{- if contains .Chart.Name .Release.Name -}}
{{- .Release.Name | trunc 63 | trimSuffix "-" -}}
{{- else -}}
{{- printf "%s-%s" .Release.Name .Chart.Name | trunc 63 | trimSuffix "-" -}}
{{- end -}}
{{- end -}}

{{- define "cinema.selectorLabels" -}}
app.kubernetes.io/name: {{ include "cinema.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
{{- end -}}

{{- define "cinema.labels" -}}
{{ include "cinema.selectorLabels" . }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version }}
app.kubernetes.io/version: {{ .Values.image.tag | default .Chart.AppVersion | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: uats-005
{{- end -}}

{{- define "cinema.dbSecretName" -}}
{{- if .Values.database.createSecret -}}
{{ include "cinema.fullname" . }}-db
{{- else -}}
{{ required "database.existingSecret is required when database.createSecret=false" .Values.database.existingSecret }}
{{- end -}}
{{- end -}}

{{- define "cinema.probeAction" -}}
{{- if eq .Values.probes.type "tcp" }}
tcpSocket:
  port: http
{{- else }}
httpGet:
  path: {{ .Values.probes.path }}
  port: http
{{- end }}
{{- end -}}
