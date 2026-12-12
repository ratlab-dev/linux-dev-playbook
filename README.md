# Ratlab Jenkins Shared Pipeline Library

Reusable Jenkins pipeline steps and templates for building and deploying microservices on Kubernetes.

## Functions Provided
- `buildAppImage(Map config)`: Ephemeral Kubernetes Kaniko builder that builds Dockerfiles and publishes to Harbor OCI registry.

## Fast-Path Ansible Workflows

Full from-scratch provisioning remains idempotent via `playbooks/devbox.yml`. For targeted updates, use the layered playbooks or `Makefile` targets:

| Goal | Command |
|---|---|
| Full from-scratch build | `make provision` |
| Push `gitops/` (`images.yaml`, ApplicationSets) & `kargo-config/` to Gitea | `make gitops-sync` |
| Push Helm charts & mirror missing images to Harbor | `make harbor-sync` |
| Layer 1: host baseline, Tailscale, DNS, Certbot, Docker | `make host` |
| Layer 2: OpenBao, Gitea, Jenkins, Harbor | `make platform` |
| Layer 3: Kind clusters, networks, CoreDNS, Vault trust, Nginx | `make clusters` |
| Layer 4: ArgoCD, Kargo, verify | `make mesh` |
| CoreDNS only (no Nginx/TLS) | `make k8s-coredns` |
| OpenBao Kubernetes auth/PKI roles only | `make k8s-vault` |
| Nginx reverse proxy for Kind APIs only | `make k8s-proxy` |
| Syntax-check all playbooks | `make syntax-check` |
