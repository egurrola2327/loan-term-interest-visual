resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

locals {
  name   = "${var.project}-${var.environment}"
  suffix = random_string.suffix.result

  app_files = ["server.js", "package.json", "loan_dataset.csv", "public/index.html"]

  settings = [
    ["aws:elasticbeanstalk:environment", "EnvironmentType", "SingleInstance"],
    ["aws:elasticbeanstalk:environment", "ServiceRole", aws_iam_role.service.arn],
    ["aws:autoscaling:launchconfiguration", "IamInstanceProfile", aws_iam_instance_profile.ec2.name],
    ["aws:autoscaling:launchconfiguration", "DisableIMDSv1", "true"],
    ["aws:ec2:instances", "InstanceTypes", var.instance_type],
    ["aws:elasticbeanstalk:application:environment", "ENVIRONMENT", var.environment],
    ["aws:elasticbeanstalk:cloudwatch:logs", "StreamLogs", "true"],
    ["aws:elasticbeanstalk:cloudwatch:logs", "RetentionInDays", tostring(var.log_retention_days)],
  ]
}

# Zip only the files the app needs
data "archive_file" "app" {
  type        = "zip"
  output_path = "${path.module}/build/app-${var.environment}.zip"

  dynamic "source" {
    for_each = local.app_files
    content {
      filename = source.value
      content  = file("${path.module}/../${source.value}")
    }
  }
}

resource "aws_s3_bucket" "artifacts" {
  bucket = "${local.name}-artifacts-${local.suffix}"

  lifecycle {
    precondition {
      condition     = terraform.workspace == var.environment
      error_message = "Workspace and environment do not match."
    }
  }
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "app" {
  bucket      = aws_s3_bucket.artifacts.id
  key         = "app-${data.archive_file.app.output_md5}.zip"
  source      = data.archive_file.app.output_path
  source_hash = data.archive_file.app.output_md5
}

# Role used by the EC2 instance
resource "aws_iam_role" "ec2" {
  name = "${local.name}-ec2-${local.suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "web_tier" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkWebTier"
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.name}-ec2-${local.suffix}"
  role = aws_iam_role.ec2.name
}

# Role used by the Elastic Beanstalk service
resource "aws_iam_role" "service" {
  name = "${local.name}-eb-${local.suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "elasticbeanstalk.amazonaws.com" }
      Condition = { StringEquals = { "sts:ExternalId" = "elasticbeanstalk" } }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "health" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSElasticBeanstalkEnhancedHealth"
}

resource "aws_iam_role_policy_attachment" "updates" {
  role       = aws_iam_role.service.name
  policy_arn = "arn:aws:iam::aws:policy/AWSElasticBeanstalkManagedUpdatesCustomerRolePolicy"
}

data "aws_elastic_beanstalk_solution_stack" "node" {
  most_recent = true
  name_regex  = "^64bit Amazon Linux 2023 (.*) running Node.js 24$"
}

resource "aws_elastic_beanstalk_application" "app" {
  name = "${local.name}-${local.suffix}"
}

resource "aws_elastic_beanstalk_application_version" "app" {
  name        = data.archive_file.app.output_md5
  application = aws_elastic_beanstalk_application.app.name
  bucket      = aws_s3_bucket.artifacts.id
  key         = aws_s3_object.app.key
}

resource "aws_elastic_beanstalk_environment" "app" {
  name                = local.name
  application         = aws_elastic_beanstalk_application.app.name
  solution_stack_name = data.aws_elastic_beanstalk_solution_stack.node.name
  version_label       = aws_elastic_beanstalk_application_version.app.name

  dynamic "setting" {
    for_each = local.settings
    content {
      namespace = setting.value[0]
      name      = setting.value[1]
      value     = setting.value[2]
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.web_tier,
    aws_iam_role_policy_attachment.health,
    aws_iam_role_policy_attachment.updates,
  ]
}
