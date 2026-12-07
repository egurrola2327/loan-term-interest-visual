output "app_url" {
  value = "http://${aws_elastic_beanstalk_environment.app.cname}"
}

output "artifact_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}
