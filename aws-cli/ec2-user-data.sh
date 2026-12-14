#!/bin/bash
set -euxo pipefail

# Install Amazon Corretto Java 21 and MySQL CLI client (mariadb105) on Amazon Linux 2023
dnf update -y
dnf install -y java-21-amazon-corretto-headless mariadb105
