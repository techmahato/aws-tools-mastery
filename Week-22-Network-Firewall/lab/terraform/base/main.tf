# Course lab VPC for AWS Network Firewall (used from Module 2 to Module 16)
#
# What this builds (per AZ, az_count = 1 or 2):
#   - firewall subnet  10.0.0.x/28   -> holds the firewall endpoint only
#   - protected subnet 10.0.2.0/24 (AZ1), 10.0.3.0/24 (AZ2) -> holds the test EC2
#   - internet gateway + an "edge" route table attached to the IGW (ingress routing)
#   - one t3.micro Amazon Linux 2023 test instance per AZ, reachable with SSM Session Manager
#
# Routing switch:
#   firewall_endpoint_ids = []                 -> protected subnet goes straight to the IGW (no firewall)
#   firewall_endpoint_ids = ["vpce-..."]       -> traffic goes through the Network Firewall endpoint
#   enable_classic_firewall = true             -> Terraform also builds a Classic firewall (Module 8/14)
#                                                 and routes through it automatically
#
# Cost: VPC, subnets, IGW and route tables are free. t3.micro is Free Tier eligible.
#       The Classic firewall (only when enable_classic_firewall = true) costs $0.395/hour per AZ.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project = "nfw-course"
    }
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs             = slice(data.aws_availability_zones.available.names, 0, var.az_count)
  firewall_cidrs  = ["10.0.0.0/28", "10.0.0.16/28"]
  protected_cidrs = ["10.0.2.0/24", "10.0.3.0/24"]

  # Which endpoint each AZ routes through. Empty list = no firewall in the path.
  classic_endpoint_ids = var.enable_classic_firewall ? [
    for az in local.azs : one([
      for s in tolist(aws_networkfirewall_firewall.classic[0].firewall_status[0].sync_states) :
      s.attachment[0].endpoint_id if s.availability_zone == az
    ])
  ] : []

  endpoint_ids = var.enable_classic_firewall ? local.classic_endpoint_ids : var.firewall_endpoint_ids
  use_firewall = length(local.endpoint_ids) == var.az_count
}

# ---------------- VPC and gateway ----------------

resource "aws_vpc" "lab" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "nfw-lab-vpc" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "nfw-lab-igw" }
}

# ---------------- Subnets ----------------

resource "aws_subnet" "firewall" {
  count             = var.az_count
  vpc_id            = aws_vpc.lab.id
  cidr_block        = local.firewall_cidrs[count.index]
  availability_zone = local.azs[count.index]
  tags              = { Name = "nfw-lab-firewall-${local.azs[count.index]}" }
}

resource "aws_subnet" "protected" {
  count                   = var.az_count
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = local.protected_cidrs[count.index]
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true # single-zone IGW pattern from the guide (pp. 20-25)
  tags                    = { Name = "nfw-lab-protected-${local.azs[count.index]}" }
}

# ---------------- Route tables ----------------

# Firewall subnet: anything not local goes to the internet gateway.
resource "aws_route_table" "firewall" {
  vpc_id = aws_vpc.lab.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
  tags = { Name = "nfw-lab-rt-firewall" }
}

resource "aws_route_table_association" "firewall" {
  count          = var.az_count
  subnet_id      = aws_subnet.firewall[count.index].id
  route_table_id = aws_route_table.firewall.id
}

# Protected subnet: one route table per AZ, because each AZ uses its own endpoint.
resource "aws_route_table" "protected" {
  count  = var.az_count
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "nfw-lab-rt-protected-${local.azs[count.index]}" }
}

# One default route per AZ. Terraform changes its target in place:
#   no firewall  -> internet gateway
#   firewall     -> firewall endpoint in the same AZ
resource "aws_route" "protected_default" {
  count                  = var.az_count
  route_table_id         = aws_route_table.protected[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = local.use_firewall ? null : aws_internet_gateway.igw.id
  vpc_endpoint_id        = local.use_firewall ? try(local.endpoint_ids[count.index], null) : null
}

resource "aws_route_table_association" "protected" {
  count          = var.az_count
  subnet_id      = aws_subnet.protected[count.index].id
  route_table_id = aws_route_table.protected[count.index].id
}

# Edge route table attached to the IGW (ingress routing): return traffic from the
# internet to the protected subnet must also go through the firewall endpoint,
# otherwise routing is asymmetric (guide p. 18).
resource "aws_route_table" "igw_edge" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "nfw-lab-rt-igw-edge" }
}

resource "aws_route" "igw_edge_to_firewall" {
  count                  = local.use_firewall ? var.az_count : 0
  route_table_id         = aws_route_table.igw_edge.id
  destination_cidr_block = local.protected_cidrs[count.index]
  vpc_endpoint_id        = try(local.endpoint_ids[count.index], null)
}

resource "aws_route_table_association" "igw_edge" {
  gateway_id     = aws_internet_gateway.igw.id
  route_table_id = aws_route_table.igw_edge.id
}

# ---------------- Test instances (SSM, no SSH, no inbound rules) ----------------

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_iam_role" "ssm" {
  name = "nfw-lab-ec2-ssm"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ssm" {
  name = "nfw-lab-ec2-ssm"
  role = aws_iam_role.ssm.name
}

resource "aws_security_group" "test" {
  name        = "nfw-lab-test-sg"
  description = "Test instance: no inbound, all outbound (the firewall does the filtering)"
  vpc_id      = aws_vpc.lab.id
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_instance" "test" {
  count                  = var.az_count
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.protected[count.index].id
  vpc_security_group_ids = [aws_security_group.test.id]
  iam_instance_profile   = aws_iam_instance_profile.ssm.name
  metadata_options {
    http_tokens = "required"
  }
  tags = { Name = "nfw-lab-test-${local.azs[count.index]}" }
}
