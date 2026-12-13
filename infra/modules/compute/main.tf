# Single k3s node (Ubuntu 24.04) with a stable Elastic IP.
# - IMDSv2 required; hop limit 2 so pods (ESO, backup job, app) can use the
#   LabInstanceProfile credentials through the pod network.
# - No key pair and no port 22: administration through SSM Session Manager.

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_instance" "node" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [var.security_group_id]
  iam_instance_profile   = var.instance_profile
  ebs_optimized          = true
  monitoring             = false

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true
    tags                  = { Name = "${var.prefix}-k3s-root" }
  }

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    prefix       = var.prefix
    region       = var.region
    ecr_registry = var.ecr_registry
    k3s_version  = var.k3s_version
    helm_version = var.helm_version
  })

  tags = { Name = "${var.prefix}-k3s" }

  lifecycle {
    # A newer Ubuntu AMI must not silently replace the running node.
    ignore_changes = [ami, user_data]
  }
}

resource "aws_eip" "node" {
  domain   = "vpc"
  instance = aws_instance.node.id
  tags     = { Name = "${var.prefix}-eip" }
}
