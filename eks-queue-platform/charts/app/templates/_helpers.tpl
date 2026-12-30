{{/* Shared pieces, so the parts can't drift apart. */}}

{{/* Labels for one component. Call with (dict "root" $ "component" "backend"). */}}
{{- define "app.selector" -}}
app.kubernetes.io/name: {{ .root.Chart.Name }}
app.kubernetes.io/instance: {{ .root.Release.Name }}
app.kubernetes.io/component: {{ .component }}
{{- end }}

{{/* Pod settings. They meet the "restricted" Pod Security Standard with the block below. */}}
{{- define "app.pod" -}}
# The app never calls the Kubernetes API, so don't hand it a token for it.
automountServiceAccountToken: false
securityContext:
  runAsNonRoot: true
  seccompProfile: { type: RuntimeDefault }
{{- end }}

{{/* Image and security settings for one container. Call with (dict "root" $ "image" "backend"). */}}
{{- define "app.container" -}}
image: "{{ required "image.registry is required" .root.Values.image.registry }}/{{ .image }}:{{ required "image.tag is required" .root.Values.image.tag }}"
securityContext:
  allowPrivilegeEscalation: false
  readOnlyRootFilesystem: true
  capabilities: { drop: [ALL] }
{{- end }}

{{/* Database settings, for the backend, worker and migration. The frontend never gets them. */}}
{{- define "app.databaseEnv" -}}
env:
  - name: DATABASE_URL
    valueFrom:
      secretKeyRef: { name: {{ .Values.database.secretName }}, key: DATABASE_URL }
  {{- with .Values.database.caFile }}
  - name: DATABASE_CA_FILE
    value: {{ . }}
  {{- end }}
{{- end }}
