# Simple AWS EC2 + RDS (MySQL) Java Project

A minimal, production-clean **Spring Boot (Java 21)** REST API running on **AWS EC2** and connected privately to **AWS RDS (MySQL 8.0)** inside your default VPC, provisioned with simple **AWS CLI** commands.

```
[Client / curl] --(:8080)--> [EC2 (Spring Boot JAR + Java 21)] --(:3306)--> [RDS MySQL (app_db)]
                                (ec2-app-sg)                                   (rds-mysql-sg)
```

---

## Project Structure
- `src/main/java/com/example/awsdemo/` — Simple Task Manager REST API (`GET/POST/PATCH/DELETE /api/tasks`)
- `src/main/resources/application.yml` — MySQL datasource configured via environment variables (`DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASSWORD`)
- `aws-cli/ec2-user-data.sh` — Installs Java 21 (Amazon Corretto) and MySQL CLI client on EC2 boot
- `aws-cli/aws-cli-commands.sh` — Complete reference script of all AWS CLI commands

---

## Prerequisites
1. **AWS CLI v2** installed and configured (`aws configure`)
2. **Java 21** installed locally (Maven Wrapper `./mvnw` / `.\mvnw.cmd` is included)

---

## Step 1: Build & Test the Java App Locally

```powershell
# Windows PowerShell
.\mvnw.cmd clean package
```

```bash
# macOS / Linux / Git Bash
./mvnw clean package
```

This creates `target/aws-ec2-rds-mysql-1.0.0.jar`.

---

## Step 2: Provision EC2 & RDS MySQL Using AWS CLI

> **PowerShell tip:** Replace `$VAR = $(aws ...)` in Bash with `$VAR = (aws ...)` in PowerShell.

### 2.1 Verify AWS CLI & Get Default VPC
```bash
aws sts get-caller-identity

VPC_ID=$(aws ec2 describe-vpcs \
  --filters "Name=isDefault,Values=true" \
  --query "Vpcs[0].VpcId" \
  --output text)
echo $VPC_ID
```

### 2.2 Create Security Groups (EC2 & RDS)
```bash
# 1) EC2 Security Group: allow SSH (22) and Spring Boot (8080)
EC2_SG_ID=$(aws ec2 create-security-group \
  --group-name ec2-app-sg \
  --description "Allow SSH and Spring Boot 8080" \
  --vpc-id $VPC_ID \
  --query "GroupId" \
  --output text)

aws ec2 authorize-security-group-ingress --group-id $EC2_SG_ID --protocol tcp --port 22 --cidr 0.0.0.0/0
aws ec2 authorize-security-group-ingress --group-id $EC2_SG_ID --protocol tcp --port 8080 --cidr 0.0.0.0/0

# 2) RDS Security Group: allow MySQL (3306) ONLY from the EC2 Security Group
RDS_SG_ID=$(aws ec2 create-security-group \
  --group-name rds-mysql-sg \
  --description "Allow MySQL 3306 only from ec2-app-sg" \
  --vpc-id $VPC_ID \
  --query "GroupId" \
  --output text)

aws ec2 authorize-security-group-ingress \
  --group-id $RDS_SG_ID \
  --protocol tcp \
  --port 3306 \
  --source-group $EC2_SG_ID
```

### 2.3 Create Key Pair for SSH
```bash
aws ec2 create-key-pair \
  --key-name ec2-rds-mysql-key \
  --query "KeyMaterial" \
  --output text > ec2-rds-mysql-key.pem
```
*(Linux/macOS: run `chmod 400 ec2-rds-mysql-key.pem`. On Windows, restrict `.pem` file permissions in File Properties -> Security if `ssh` warns about open permissions.)*

### 2.4 Create RDS MySQL Instance (Free Tier `db.t3.micro`)
```bash
aws rds create-db-instance \
  --db-instance-identifier simple-mysql-db \
  --db-instance-class db.t3.micro \
  --engine mysql \
  --engine-version 8.0 \
  --allocated-storage 20 \
  --db-name app_db \
  --master-username admin \
  --master-user-password "StrongPassword123!" \
  --vpc-security-group-ids $RDS_SG_ID \
  --no-publicly-accessible \
  --backup-retention-period 0
```

### 2.5 Launch EC2 Instance (Amazon Linux 2023 + Java 21 + MySQL CLI)
```bash
INSTANCE_ID=$(aws ec2 run-instances \
  --image-id resolve:ssm:/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
  --instance-type t2.micro \
  --key-name ec2-rds-mysql-key \
  --security-group-ids $EC2_SG_ID \
  --user-data file://aws-cli/ec2-user-data.sh \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=simple-ec2-app}]" \
  --query "Instances[0].InstanceId" \
  --output text)
```

### 2.6 Wait & Fetch EC2 Public IP + RDS Endpoint
```bash
aws ec2 wait instance-running --instance-ids $INSTANCE_ID
aws rds wait db-instance-available --db-instance-identifier simple-mysql-db

EC2_IP=$(aws ec2 describe-instances \
  --instance-ids $INSTANCE_ID \
  --query "Reservations[0].Instances[0].PublicIpAddress" \
  --output text)

RDS_ENDPOINT=$(aws rds describe-db-instances \
  --db-instance-identifier simple-mysql-db \
  --query "DBInstances[0].Endpoint.Address" \
  --output text)

echo "EC2_IP=$EC2_IP"
echo "RDS_ENDPOINT=$RDS_ENDPOINT"
```

---

## Step 3: Deploy & Run on EC2 Connected to RDS

### 3.1 Copy JAR to EC2 and SSH In
```bash
scp -i ec2-rds-mysql-key.pem target/aws-ec2-rds-mysql-1.0.0.jar ec2-user@$EC2_IP:~/app.jar
ssh -i ec2-rds-mysql-key.pem ec2-user@$EC2_IP
```

### 3.2 Verify MySQL Connection from EC2
```bash
mysql -h <RDS_ENDPOINT> -u admin -p app_db
# Enter StrongPassword123! -> type 'SHOW TABLES;' then 'exit;'
```

### 3.3 Start the Spring Boot App on EC2
```bash
DB_HOST=<RDS_ENDPOINT> \
DB_NAME=app_db \
DB_USER=admin \
DB_PASSWORD="StrongPassword123!" \
java -jar ~/app.jar
```

---

## Step 4: Test the Live API

From your local machine:
```bash
# Health check
curl http://<EC2_IP>:8080/actuator/health

# Create a task (writes to RDS MySQL)
curl -X POST http://<EC2_IP>:8080/api/tasks \
  -H "Content-Type: application/json" \
  -d '{"title":"Verify EC2 to RDS","description":"Stored in AWS RDS MySQL"}'

# List tasks (reads from RDS MySQL)
curl http://<EC2_IP>:8080/api/tasks

# Mark task #1 completed
curl -X PATCH http://<EC2_IP>:8080/api/tasks/1/complete

# Delete task #1
curl -X DELETE http://<EC2_IP>:8080/api/tasks/1
```

---

## Step 5: Cleanup / Teardown (Avoid AWS Charges)

```bash
# 1. Terminate EC2 instance
aws ec2 terminate-instances --instance-ids $INSTANCE_ID
aws ec2 wait instance-terminated --instance-ids $INSTANCE_ID

# 2. Delete RDS MySQL instance (skip final snapshot)
aws rds delete-db-instance --db-instance-identifier simple-mysql-db --skip-final-snapshot
aws rds wait db-instance-deleted --db-instance-identifier simple-mysql-db

# 3. Delete Security Groups (RDS SG first, then EC2 SG)
aws ec2 delete-security-group --group-id $RDS_SG_ID
aws ec2 delete-security-group --group-id $EC2_SG_ID

# 4. Delete Key Pair
aws ec2 delete-key-pair --key-name ec2-rds-mysql-key
rm -f ec2-rds-mysql-key.pem
```
