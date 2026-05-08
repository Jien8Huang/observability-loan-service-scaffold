################################################################################
# Datadog Agent Helm release. Gated on var.datadog_api_key being non-empty so
# the rest of the stack applies cleanly before the Day 4 trial signup.
################################################################################

resource "helm_release" "datadog_agent" {
  count = var.datadog_api_key != "" ? 1 : 0

  name       = "datadog"
  repository = "https://helm.datadoghq.com"
  chart      = "datadog"
  version    = "3.65.0"
  namespace  = "datadog"

  values = [file("${path.module}/../../observability/datadog-agent/values.yaml")]

  # Pin site to the EU site (matches eu-west-2 region alignment).
  set {
    name  = "datadog.site"
    value = var.datadog_site
  }

  set {
    name  = "datadog.clusterName"
    value = module.eks.cluster_name
  }

  depends_on = [
    kubernetes_secret.datadog,
    module.eks,
  ]
}
