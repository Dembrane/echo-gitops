# The two state buckets in the legacy project hold the organisation's state (projects and the
# production operator's key, plus this root's staging and ops keys) and the EU instance's. Every
# key with object rights in the legacy project could read them, production's runtime key among
# them. Now they answer only the identity that applies those roots (eu-dembrane-operator) and the
# organisation owner.
#
# The principals come from ~/.config/dembrane-org/state-policy.env (application and user ids,
# kept out of this public repository). No default on purpose: a plan without them fails instead
# of proposing to drop the policies.

variable "legacy_state_principals" {
  type        = list(string)
  description = "Who may use the legacy state buckets: [\"application_id:<operator>\", \"user_id:<owner>\"]."
  validation {
    condition     = length(var.legacy_state_principals) >= 2
    error_message = "Name the operator application and the owner, so nobody is locked out."
  }
}

resource "scaleway_object_bucket_policy" "legacy_state" {
  for_each   = toset(["dembrane-org-tfstate", "dembrane-eu-tfstate"])
  project_id = var.legacy_project_id
  region     = "fr-par"
  bucket     = each.key
  policy = jsonencode({
    Version = "2023-04-17"
    Id      = each.key
    Statement = [{
      Sid       = "operator-and-owner-only"
      Effect    = "Allow"
      Principal = { SCW = var.legacy_state_principals }
      Action    = ["s3:*"]
      Resource  = [each.key, "${each.key}/*"]
    }]
  })
}
