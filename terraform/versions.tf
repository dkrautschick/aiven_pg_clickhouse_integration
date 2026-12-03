terraform {
  required_version = ">= 1.3"

  required_providers {
    aiven = {
      source  = "aiven/aiven"
      version = ">= 4.0.0, < 5.0.0"
    }
  }
}

# Authentication: export AIVEN_TOKEN=<your token> (create one in the Aiven Console under User information > Tokens),
# or set the aiven_api_token variable.
provider "aiven" {
  api_token = var.aiven_api_token
}
