# Phase 8 Learning Notes – AWS EKS Cloud Demonstration (Runbook & Safety Guide)

> **Status Note:** No AWS cloud resources have been created yet (`enable_eks = false`, `enable_nat_gateway = false`, and AWS credentials have not been configured). This note documents the verified Terraform & Kubernetes runbook ready for your explicit approval.

## 1. What We Prepared
1. **Cost-Gated EKS Terraform Module (`terraform/modules/eks/main.tf`):**
   - Managed EKS cluster (`version = "1.36"`, standard support without `$0.60/hr` extended-support fees).
   - Private subnets for worker nodes (`2× t3.medium`, `20 GiB` disk).
   - Control-plane CloudWatch logs (`api`, `audit`, `authenticator`) + application log group with `7`-day retention.
   - EKS IRSA OIDC provider + node IAM policies (`AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy`, `AmazonEC2ContainerRegistryReadOnly`, `CloudWatchAgentServerPolicy`).
2. **EKS GitOps Values (`cloudops-gitops/environments/eks-dev/values.yaml`):**
   - Configured with `ClusterIP` (using `kubectl port-forward` during short demos to avoid `~$18/month` AWS Load Balancer costs) and ECR image placeholder.

## 2. Why We Designed It This Way
- **Why `enable_eks` & `enable_nat_gateway` default to `false`:** Running EKS (`$0.10/hr`) + 2× `t3.medium` (`$0.0896/hr`) + 1 NAT GW (`$0.056/hr`) 24/7 costs `~$179/month`. Keeping them gated keeps a 2-hour live demo under **`$1.00`**.
- **Why `ClusterIP` + `port-forward` instead of `LoadBalancer`:** An AWS ALB/NLB adds hourly + LCU charges and can block `terraform destroy` if Kubernetes doesn't delete the Load Balancer first.

## 3. How the EKS Demo Flow Works (When Approved)
1. Authenticate AWS CLI (`bash scripts/aws-preflight.sh` verifies non-root identity in `ap-south-1`).
2. Bootstrap S3 remote state bucket (`terraform/bootstrap/`) -> migrate state with `use_lockfile = true`.
3. Apply Phase 4/5 foundation (`VPC` + `ECR` + `GitHub OIDC` with `enable_eks = false`, `enable_nat_gateway = false`).
4. Push `cloudops-app` to GitHub -> OIDC job pushes immutable `sha-<7>` image to ECR and updates `cloudops-gitops/environments/eks-dev/values.yaml`.
5. Review `terraform plan` with `enable_eks = true`, `enable_nat_gateway = true`, and `allowed_api_cidrs = ["<your-ip>/32"]` -> approve & apply (~12–15 min).
6. Run `aws eks update-kubeconfig --region ap-south-1 --name cloudops-dev-eks`, install ArgoCD, sync `cloudops-gitops` (`eks-dev`), verify pods + `port-forward` + CloudWatch logs.
7. Immediately run verified teardown (`kubectl delete application ...` -> `terraform destroy` with `enable_eks = false` or full destroy), keeping S3 state bucket until cleanup is confirmed!

## 4. Important Commands
```bash
# Verify non-root AWS CLI credentials
bash scripts/aws-preflight.sh

# Connect kubectl to EKS (after approved apply)
aws eks update-kubeconfig --region ap-south-1 --name cloudops-dev-eks
kubectl get nodes -o wide

# Safe access without creating an AWS Load Balancer
kubectl port-forward -n cloudops-dev svc/cloudops-app 8080:80

# Verify zero lingering load balancers or EC2 instances after teardown
aws eks list-clusters --region ap-south-1
aws ec2 describe-nat-gateways --region ap-south-1 --filter Name=state,Values=available
aws elbv2 describe-load-balancers --region ap-south-1
```

## 5. Common Pitfalls & Prevention
1. **Pitfall:** Running `terraform destroy` while Kubernetes still owns an AWS Load Balancer (`LoadBalancer` Service/Ingress) leaves orphaned ENIs and fails VPC deletion.
   - **Prevention:** Use `ClusterIP` for short demos, or delete ArgoCD/Ingress/LoadBalancer Services cleanly *before* `terraform destroy`.
2. **Pitfall:** Leaving `allowed_api_cidrs` as `127.0.0.1/32` placeholder causes `kubectl` to time out.
   - **Prevention:** Pass your live public `/32` IP (`curl -s ifconfig.me`) at demo apply time.

## 6. Five Interview Questions and Answers
**Q1: What is the EKS control plane vs worker node data plane?**
- **A:** AWS manages the control plane (`kube-apiserver`, `etcd`, scheduler, controller-manager) across multiple AZs for `$0.10/hr`, while EC2 worker nodes run inside your VPC private subnets and host your application pods.

**Q2: How do EKS worker nodes authenticate to pull images from a private Amazon ECR repository?**
- **A:** The EC2 node IAM role (`cloudops-dev-eks-node-role`) attaches `AmazonEC2ContainerRegistryReadOnly`, allowing kubelet/containerd to fetch short-lived ECR tokens automatically.

**Q3: Why is `IRSA` (IAM Roles for Service Accounts) important on EKS?**
- **A:** Instead of giving every pod on a node the broad EC2 instance IAM role, EKS's OIDC issuer (`aws_iam_openid_connect_provider.eks`) lets specific Kubernetes ServiceAccounts assume scoped IAM roles.

**Q4: What is the safest order to tear down an EKS cluster managed by Terraform and ArgoCD?**
- **A:** First delete Kubernetes LoadBalancers/ArgoCD apps (`kubectl delete`), wait for AWS ENIs/LBs to disappear, then run `terraform destroy` on the main stack, verify AWS Console/CLI shows zero NAT Gateways/EC2/EKS left, and preserve the S3 state bucket until cleanup is confirmed.

**Q5: Why should you pick an EKS Kubernetes version in Standard Support (`1.36`/`1.37`) instead of Extended Support?**
- **A:** AWS charges an extra `$0.60/hour` (`$0.70/hr` total!) for EKS clusters running versions in Extended Support.

## 7. What I Should Remember
- Never apply Terraform without reviewing the exact `terraform plan` and hourly cost.
- Always run a post-teardown CLI check for EKS clusters, EC2 instances, NAT Gateways, and Load Balancers.
