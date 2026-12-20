resource "aws_iam_role" "github_plan" {
  name = "expense-tracker-github-plan"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Effect = "Allow"

      Principal = {
        Federated = aws_iam_openid_connect_provider.github.arn
      }

      Action = "sts:AssumeRoleWithWebIdentity"

      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"

          "token.actions.githubusercontent.com:sub" = "repo:nourchalabi@265462917/cloud-expense-tracker@1495155943:environment:terraform-plan"


        }
      }
    }]
  })

  tags = {
    Project = "Cloud Expense Tracker"
    Purpose = "Terraform Plan"
  }
}

resource "aws_iam_role_policy" "github_plan_state" {
  name = "expense-tracker-plan-state"
  role = aws_iam_role.github_plan.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ListStateBucket"
        Effect = "Allow"

        Action = [
          "s3:ListBucket",
          "s3:GetBucketLocation"
        ]

        Resource = "arn:aws:s3:::expense-tracker-tfstate-270178406997"
      },
      {
        Sid    = "ReadTerraformState"
        Effect = "Allow"

        Action = [
          "s3:GetObject"
        ]

        Resource = [
          "arn:aws:s3:::expense-tracker-tfstate-270178406997/aws/terraform.tfstate",
          "arn:aws:s3:::expense-tracker-tfstate-270178406997/gcp/terraform.tfstate"
        ]
      },
      {
        Sid    = "TerraformStateLocking"
        Effect = "Allow"

        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject"
        ]

        Resource = [
          "arn:aws:s3:::expense-tracker-tfstate-270178406997/aws/terraform.tfstate.tflock",
          "arn:aws:s3:::expense-tracker-tfstate-270178406997/gcp/terraform.tfstate.tflock"
        ]
      }
    ]
  })
}

output "github_plan_role_arn" {
  value = aws_iam_role.github_plan.arn
}
resource "aws_iam_role_policy_attachment" "github_plan_readonly" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}
