# Cloud Expense Tracker

## Project Overview

Cloud Expense Tracker is a multi-cloud web application that allows users to sign in, manage expenses, and upload receipts.

The application uses Amazon Web Services (AWS) and Google Cloud Platform (GCP).

## Live Application

https://expense-tracker-270178406997.web.app

## Architecture

```mermaid
flowchart TD
    U[User Browser]
    E[Microsoft Entra ID]
    F[Google Firebase Hosting]
    G[Google Analytics 4]
    A[AWS API Gateway]
    L[AWS Lambda API]
    D[Amazon DynamoDB]
    S[Private Amazon S3 Bucket]
    P[AWS Lambda Receipt Processor]
    K[AWS Secrets Manager]

    U --> F
    U <--> E
    F --> G
    U -->|JWT Token| A
    A --> L
    L --> D
    L --> S
    S -->|Upload Event| P
    P --> D
    P --> K
```

## Cloud Components

| Component | Service |
|---|---|
| Frontend | Google Firebase Hosting |
| Backend API | AWS API Gateway and Lambda |
| Database | Amazon DynamoDB |
| Object Storage | Private Amazon S3 |
| Event Processing | AWS Lambda |
| Authentication | Microsoft Entra ID |
| Secrets | AWS Secrets Manager |
| Analytics | Google Analytics 4 |
| Monitoring | Amazon CloudWatch |
| Infrastructure | Terraform |
| CI/CD | GitHub Actions with OIDC |

## Multi-Cloud Design

Google Cloud hosts the frontend, while AWS provides the backend,
database, storage and event-driven processing.

The frontend communicates with the AWS backend through HTTPS.

## Infrastructure as Code

Terraform configurations are located in:

- infra/bootstrap
- infra/aws
- infra/gcp

Both cloud stacks use remote Terraform state stored in Amazon S3
with encryption and state locking.

## Authentication and Security

- Microsoft Entra ID authentication
- JWT validation through AWS API Gateway
- Private and encrypted S3 storage
- AWS Secrets Manager
- GitHub Actions authentication through OIDC
- Manual approval for privileged Terraform planning

## Analytics

Google Analytics 4 tracks the following custom events:

- add_expense
- upload_receipt

## CI/CD

Pull requests trigger:

- Frontend build
- Backend Python validation
- AWS Terraform Plan
- GCP Terraform Validation

Merging into main automatically deploys the frontend to Firebase
Hosting using Google Cloud OIDC authentication.

### Successful Pipeline Runs

- [Terraform Plan](https://github.com/nourchalabi/cloud-expense-tracker/actions/runs/50613631331)
- [Automatic Deployment](https://github.com/nourchalabi/cloud-expense-tracker/actions/runs/50613862390)

## Deployment

Prerequisites:

- Terraform 1.10 or later
- AWS CLI
- Google Cloud CLI
- Node.js
- Firebase CLI
- Microsoft Entra ID application registration
- Google Cloud billing account

Initialize and apply the bootstrap stack first, followed by the
AWS and GCP stacks using the appropriate cloud credentials.

Build the frontend:

    cd frontend
    npm ci
    npm run build

Frontend deployment is automated through GitHub Actions.

## Cost Estimate

The architecture uses serverless and managed cloud services
to minimize infrastructure costs.

Target project cost: below USD 30.

Actual billing screenshots: pending.

## Manually Configured Resources

Microsoft Entra ID application registration, GA4 configuration,
and GitHub environment approval settings are configured separately
from the AWS and GCP Terraform stacks.

## Current Limitations

- AWS CI Terraform Plan uses refresh=false.
- GCP CI performs Terraform validation rather than a full plan.
- Automatic deployment currently covers Firebase Hosting.
- AWS infrastructure changes are applied separately using Terraform.

## Future Improvements

- Full multi-cloud Terraform CI/CD.
- More granular IAM permissions.
- Automated infrastructure drift detection.
- Additional automated tests.

## Author

Nour Chalabi

Computer Engineering - Akdeniz University

Application development, cloud infrastructure, authentication,
analytics, Terraform and CI/CD.

## Demo Video

Video link: pending.

## Cloud Cost Management

### AWS Cost Explorer
![AWS Cost Explorer](docs/screenshots/p1.png)

### Google Cloud Billing
![Google Cloud Billing](docs/screenshots/p2.png)

### AWS Budget
![AWS Budget](docs/screenshots/p3.png)

