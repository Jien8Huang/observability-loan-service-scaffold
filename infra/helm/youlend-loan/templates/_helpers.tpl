{{/*
Expand the name of the chart.
*/}}
{{- define "youlend-loan.name" -}}
{{- default .Chart.Name .Values.nameOverride | trunc 63 | trimSuffix "-" -}}
{{- end -}}

{{/*
Common labels applied to every resource. The `tags.datadoghq.com/*` keys are
picked up by the Datadog Agent and propagated to all pod traces, metrics, and logs.
*/}}
{{- define "youlend-loan.labels" -}}
app.kubernetes.io/name: {{ include "youlend-loan.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/version: {{ .Values.api.image.tag | quote }}
app.kubernetes.io/managed-by: {{ .Release.Service }}
app.kubernetes.io/part-of: {{ .Values.global.service }}
tags.datadoghq.com/env: {{ .Values.global.env | quote }}
tags.datadoghq.com/version: {{ .Values.api.image.tag | quote }}
tags.datadoghq.com/team: {{ .Values.global.team | quote }}
{{- end -}}

{{- define "youlend-loan.api.labels" -}}
{{ include "youlend-loan.labels" . }}
app.kubernetes.io/component: api
tags.datadoghq.com/service: {{ .Values.global.service }}-api
{{- end -}}

{{- define "youlend-loan.web.labels" -}}
{{ include "youlend-loan.labels" . }}
app.kubernetes.io/component: web
tags.datadoghq.com/service: {{ .Values.global.service }}-web
{{- end -}}

{{- define "youlend-loan.api.selectorLabels" -}}
app.kubernetes.io/name: {{ include "youlend-loan.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: api
{{- end -}}

{{- define "youlend-loan.web.selectorLabels" -}}
app.kubernetes.io/name: {{ include "youlend-loan.name" . }}
app.kubernetes.io/instance: {{ .Release.Name }}
app.kubernetes.io/component: web
{{- end -}}

{{/*
OTel + Datadog environment for the API pod.
HOST_IP comes from the Downward API and points at the Datadog Agent's host port.
*/}}
{{- define "youlend-loan.otelEnv" -}}
- name: HOST_IP
  valueFrom:
    fieldRef:
      fieldPath: status.hostIP
{{- if .Values.otel.enabled }}
- name: OTEL_EXPORTER_OTLP_ENDPOINT
  value: "http://$(HOST_IP):{{ .Values.otel.hostPort }}"
- name: OTEL_EXPORTER_OTLP_PROTOCOL
  value: {{ .Values.otel.exporterProtocol | quote }}
{{- end }}
- name: DD_SERVICE
  value: "{{ .Values.global.service }}-api"
- name: DD_ENV
  value: {{ .Values.global.env | quote }}
- name: DD_VERSION
  value: {{ .Values.api.image.tag | quote }}
{{- end -}}
