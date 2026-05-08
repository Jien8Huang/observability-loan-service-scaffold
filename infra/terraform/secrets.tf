################################################################################
# Datadog API + APP keys as a Kubernetes secret in the `datadog` namespace.
#
# Gated on var.datadog_api_key being non-empty so the rest of the stack can
# `terraform apply` cleanly before the Datadog free trial is signed up
# (signup happens Day 4 to maximise reviewer window — see origin doc).
################################################################################

resource "kubernetes_namespace" "datadog" {
  count = var.datadog_api_key != "" ? 1 : 0

  metadata {
    name = "datadog"
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

resource "kubernetes_secret" "datadog" {
  count = var.datadog_api_key != "" ? 1 : 0

  metadata {
    name      = "dd-secret"
    namespace = kubernetes_namespace.datadog[0].metadata[0].name
  }

  data = {
    "api-key" = var.datadog_api_key
    "app-key" = var.datadog_app_key
  }

  type = "Opaque"
}
