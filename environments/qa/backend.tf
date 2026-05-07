terraform {
  backend "s3" {
    bucket         = "data-platform-iac-tfstate-199489444333"
    key            = "qa/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "data-platform-iac-tfstate-lock"
    encrypt        = true
  }
}
