################################################################################
# chaos-mesh — Helm install with default RBAC. Dashboard disabled (saves resources
# in the small demo cluster); experiments are applied via `kubectl apply` from
# scripts/chaos-experiment.sh.
################################################################################

resource "kubernetes_namespace" "chaos_mesh" {
  metadata {
    name = "chaos-mesh"
    labels = {
      "app.kubernetes.io/managed-by" = "terraform"
    }
  }
}

resource "helm_release" "chaos_mesh" {
  name       = "chaos-mesh"
  repository = "https://charts.chaos-mesh.org"
  chart      = "chaos-mesh"
  version    = "2.6.3"
  namespace  = kubernetes_namespace.chaos_mesh.metadata[0].name

  set {
    name  = "chaosDaemon.runtime"
    value = "containerd"
  }
  set {
    name  = "chaosDaemon.socketPath"
    value = "/run/containerd/containerd.sock"
  }
  set {
    name  = "dashboard.create"
    value = "false"
  }
}
