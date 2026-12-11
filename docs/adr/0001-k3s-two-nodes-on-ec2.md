# 0001. Kubernetes: k3s on two EC2 nodes, public edge + private data node

- Status: accepted
- Variant: `cluster = k3s-2-nodes`

## Context
The app must run on Kubernetes with at least two replicas, an ingress, an HPA and a node failure
drill. The cloud is an AWS Academy Learner Lab: no IAM role creation, sessions that stop the VMs
after a few hours, and a small credit budget. EKS costs $0.10/h for the control plane alone and
needs IAM roles we can't create.

## Decision
k3s `v1.33` on two EC2 instances, built by Terraform and bootstrapped by user data:
- **server** (`t3.medium`, public subnet, Elastic IP): control plane, Traefik ingress, the
  self-hosted CI runner. Only 80/443 are open.
- **agent** (`t3.large`, private subnet, no public IP): PostgreSQL, Prometheus, Loki, Grafana.
  Stateful pods are pinned to it with `nodeSelector: tier=private`.

Stateless pods (app, Traefik, ESO) can run on either node, so draining the server moves them
to the agent and the app keeps answering through the server's Elastic IP (klipper-lb stays on
the node as a DaemonSet).

## Alternatives
- **EKS**: managed control plane, but IAM roles are not allowed in Learner Lab and it is costly.
- **k3s on one node**: cheaper, but no real failure drill.
- **kind/k3d locally**: the rubric caps orchestration at half points.

## Consequences
+ Real multi-node cluster for about $0.13/h, rebuilt from zero by `terraform apply`.
+ Data stays in the private subnet.
- The control plane is a single node (no HA etcd); losing the server VM stops scheduling,
  although running pods on the agent keep working. Acceptable for a course project.
