.PHONY: provision host platform clusters mesh gitops-sync harbor-sync k8s-coredns k8s-vault k8s-proxy gitlab gitlab-proxy verify syntax-check

ANSIBLE_PLAYBOOK ?= ansible-playbook

provision: ## Full from-scratch idempotent provisioning
	$(ANSIBLE_PLAYBOOK) playbooks/devbox.yml

host: ## Layer 1: baseline, tailscale, dns, certbot, docker
	$(ANSIBLE_PLAYBOOK) playbooks/01-host.yml

platform: ## Layer 2: openbao, gitea, jenkins, harbor
	$(ANSIBLE_PLAYBOOK) playbooks/02-platform.yml

clusters: ## Layer 3: kind clusters, networks, coredns, vault trust, nginx
	$(ANSIBLE_PLAYBOOK) playbooks/03-clusters.yml

mesh: ## Layer 4: argocd, kargo, verify
	$(ANSIBLE_PLAYBOOK) playbooks/04-mesh-gitops.yml

gitops-sync: ## Fast path: push gitops/ and kargo-config/ to Gitea only
	$(ANSIBLE_PLAYBOOK) playbooks/gitops-sync.yml

harbor-sync: ## Fast path: mirror missing Helm charts/images to Harbor only
	$(ANSIBLE_PLAYBOOK) playbooks/artifacts.yml

k8s-coredns: ## Fast path: update CoreDNS on Kind clusters only (no Nginx/TLS)
	$(ANSIBLE_PLAYBOOK) playbooks/03-clusters.yml --tags kind_coredns

k8s-vault: ## Fast path: reconcile OpenBao Kubernetes auth and PKI roles only
	$(ANSIBLE_PLAYBOOK) playbooks/03-clusters.yml --tags kind_vault

k8s-proxy: ## Fast path: reconcile Nginx reverse proxy for Kind APIs only
	$(ANSIBLE_PLAYBOOK) playbooks/03-clusters.yml --tags kind_proxy

gitlab: ## Fast path: deploy/update GitLab CE container and Nginx proxy
	$(ANSIBLE_PLAYBOOK) playbooks/02-platform.yml --tags gitlab

gitlab-proxy: ## Fast path: reconcile GitLab Nginx reverse proxy and DNS only
	$(ANSIBLE_PLAYBOOK) playbooks/02-platform.yml --tags gitlab_proxy

gitlab-runner: ## Fast path: deploy and register Docker-based GitLab Runner
	$(ANSIBLE_PLAYBOOK) playbooks/02-platform.yml --tags gitlab_runner

verify: ## Run verification role only
	$(ANSIBLE_PLAYBOOK) playbooks/04-mesh-gitops.yml --tags verify

syntax-check: ## Syntax-check all layered and fast-path playbooks
	for pb in playbooks/01-host.yml playbooks/02-platform.yml playbooks/03-clusters.yml playbooks/04-mesh-gitops.yml playbooks/gitops-sync.yml playbooks/artifacts.yml playbooks/devbox.yml; do \
		$(ANSIBLE_PLAYBOOK) --syntax-check "$$pb" || exit 1; \
	done
