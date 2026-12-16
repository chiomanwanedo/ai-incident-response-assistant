
variable "alert_email" {
  description = "Email address that receives incident alerts"
  type        = string
}

variable "anomaly_monitor_arn" {
  description = "ARN of the account's existing Cost Anomaly Detection monitor"
  type        = string
}
