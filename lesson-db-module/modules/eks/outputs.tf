output "cluster_name" {
  description = "Назва кластера"
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "API endpoint кластера"
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_version" {
  description = "Версія Kubernetes"
  value       = aws_eks_cluster.main.version
}

output "cluster_arn" {
  description = "ARN кластера"
  value       = aws_eks_cluster.main.arn
}

output "cluster_certificate_authority" {
  description = "CA-сертифікат кластера (base64)"
  value       = aws_eks_cluster.main.certificate_authority[0].data
}

output "node_group_name" {
  description = "Назва групи вузлів"
  value       = aws_eks_node_group.main.node_group_name
}

output "node_role_arn" {
  description = "ARN IAM-ролі вузлів"
  value       = aws_iam_role.node.arn
}

output "oidc_provider_arn" {
  description = "ARN OIDC-провайдера кластера (для IRSA)"
  value       = aws_iam_openid_connect_provider.main.arn
}

output "oidc_provider_url" {
  description = "URL OIDC-провайдера без https:// (для умов у trust policy)"
  value       = replace(aws_eks_cluster.main.identity[0].oidc[0].issuer, "https://", "")
}

output "cluster_security_group_id" {
  description = "Security Group кластера (призначена вузлам managed node group) — для доступу подів до інших сервісів, напр. RDS"
  value       = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
}
