# The Terraform state of this root holds every password and kubeconfig it makes, so its bucket
# answers only this root's operator and the organisation owner. Other keys of the project (the
# app's runtime key has object rights project-wide) get nothing. The bucket itself was made once
# by hand (README); only its policy is here.
#
# The principals come from ~/.config/dembrane-staging/state-policy.env (application and user ids,
# kept out of this public repository). There is no default on purpose: a plan without them fails
# instead of proposing to drop the policy.

variable "state_principals" {
  type        = list(string)
  description = "Who may use the state bucket: [\"application_id:<operator>\", \"user_id:<owner>\"]."
  validation {
    condition     = length(var.state_principals) >= 2
    error_message = "Name the operator application and the owner, so nobody is locked out."
  }
}

resource "scaleway_object_bucket_policy" "state" {
  region = "fr-par"
  bucket = "dembrane-staging-tfstate"
  policy = jsonencode({
    Version = "2023-04-17"
    Id      = "dembrane-staging-tfstate"
    Statement = [{
      Sid       = "operator-and-owner-only"
      Effect    = "Allow"
      Principal = { SCW = var.state_principals }
      Action    = ["s3:*"]
      Resource  = ["dembrane-staging-tfstate", "dembrane-staging-tfstate/*"]
    }]
  })
}
