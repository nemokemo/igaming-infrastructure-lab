terraform {
  required_version = ">= 1.6"
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.36"
    }
  }
}

variable "kubeconfig" {
  type        = string
  default     = "~/.kube/config"
  description = "Explicit kubeconfig for the local kind cluster"
}
provider "kubernetes" {
  config_path    = pathexpand(var.kubeconfig)
  config_context = "kind-igaming"
}
resource "kubernetes_namespace_v1" "platform" {
  metadata {
    name = "igaming"
    labels = {
      purpose = "reliability-lab"
    }
  }
}
output "namespace" {
  value = kubernetes_namespace_v1.platform.metadata[0].name
}
