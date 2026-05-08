################################################################################
# Fluent Bit DaemonSet for log shipping to Datadog.
# Gated on the Datadog secret existing (which is itself gated on var.datadog_api_key).
################################################################################

resource "kubernetes_namespace" "logging" {
  count = var.datadog_api_key != "" ? 1 : 0

  metadata {
    name = "logging"
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

resource "kubernetes_secret" "datadog_api_key_logging" {
  count = var.datadog_api_key != "" ? 1 : 0

  metadata {
    name      = "dd-secret"
    namespace = kubernetes_namespace.logging[0].metadata[0].name
  }

  data = {
    "api-key" = var.datadog_api_key
  }

  type = "Opaque"
}

resource "helm_release" "fluent_bit" {
  count = var.datadog_api_key != "" ? 1 : 0

  name       = "fluent-bit"
  repository = "https://fluent.github.io/helm-charts"
  chart      = "fluent-bit"
  version    = "0.47.10"
  namespace  = kubernetes_namespace.logging[0].metadata[0].name

  values = [file("${path.module}/../../observability/fluent-bit/values.yaml")]

  depends_on = [
    helm_release.datadog_agent,
    kubernetes_secret.datadog_api_key_logging,
  ]
}
