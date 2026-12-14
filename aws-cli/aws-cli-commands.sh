#!/bin/bash
set -euo pipefail

# ==============================================================================
# Simple AWS EC2 + RDS (MySQL) Setup & Cleanup Commands (AWS CLI v2)
# Run step-by-step or execute as a script after configuring `aws configure`.
# ==============================================================================

KEY_NAME="ec2-rds-mysql-key"
RDS_ID="simple-mysql-db"
DB_NAME="app_db"
DB_USER="admin"
DB_PASSWORD="StrongPassword123!"

echo "1. Verifying AWS CLI identity..."
aws sts get-caller-identity

echo "2. Fetching default VPC ID..."
VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=isDefault,Values=true" \
  --query "Vpcs[0].VpcId" \
  --output text)
echo "VPC_ID=$VPC_ID"

echo "3. Creating EC2 Security Group (SSH 22 + App 8080)..."
EC2_SG_ID=$(aws ec2 create-security-group \
  --group-name ec2-app-sg \
  --description "Allow SSH and Spring Boot port 8080" \
  --vpc-id "$VPC_ID" \
  --query "GroupId" \
  --output text)
echo "EC2_SG_ID=$EC2_SG_ID"

aws ec2 authorize-security-group-ingress --group-id "$EC2_SG_ID" --protocol tcp --port 22 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id "$EC2_SG_ID" --protocol tcp --port 8080 --cidr 0.0.0.0/0

echo "4. Creating RDS Security Group (MySQL 3306 ONLY from EC2 SG)..."
RDS_SG_ID=$(aws ec2 create-security-group \
  --group-name rds-mysql-sg \
  --description "Allow MySQL 3306 only from ec2-app-sg" \
  --vpc-id "$VPC_ID" \
  --query "GroupId" \
  --output text)
echo "RDS_SG_ID=$RDS_SG_ID"

aws ec2 authorize-security-group-ingress \
  --group-id "$RDS_SG_ID" \
  --protocol tcp \
  --port 3306 \
  --source-group "$EC2_SG_ID"

echo "5. Creating EC2 Key Pair..."
aws ec2 create-key-pair \
  --key-name "$KEY_NAME" \
  --query "KeyMaterial" \
  --output text > "${KEY_NAME}.pem"
chmod 400 "${KEY_NAME}.pem"

echo "6. Creating RDS MySQL 8.0 instance (takes ~5-8 minutes)..."
aws rds create-db-instance \
  --db-instance-identifier "$RDS_ID" \
  --db-instance-class db.t3.micro \
  --engine mysql \
  --engine-version 8.0 \
  --allocated-storage 20 \
  --db-name "$DB_NAME" \
  --master-username "$DB_USER" \
  --master-user-password "$DB_PASSWORD" \
  --vpc-security-group-ids "$RDS_SG_ID" \
  --no-publicly-accessible \
  --backup-retention-period 0

echo "7. Launching EC2 instance (Amazon Linux 2023 + Java 21 + MySQL client)..."
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t2.micro \
  --key-name "$KEY_NAME" \
  --security-group-ids "$EC2_SG_ID" \
  --user-data file://aws-cli/ec2-user-data.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=simple-ec2-app}]" \
  --query "Instances[0].InstanceId" \
  --output text)
echo "INSTANCE_ID=$INSTANCE_ID"

echo "8. Waiting for EC2 and RDS to become ready..."
aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
aws rds wait db-instance-available --db-instance-identifier "$RDS_ID"

EC2_IP=$(aws ec2 describe-instances \
  --instance-ids "$INSTANCE_ID" \
  --query "Reservations[0].Instances[0].PublicIpAddress" \
  --output text)

RDS_ENDPOINT=$(aws rds describe-db-instances \
  --db-instance-identifier "$RDS_ID" \
  --query "DBInstances[0].Endpoint.Address" \
  --output text)

echo "================================================================="
echo "EC2 Public IP : $EC2_IP"
echo "RDS Endpoint  : $RDS_ENDPOINT"
echo "Next: Build JAR, SCP to EC2, and start Spring Boot!"
echo "================================================================="
