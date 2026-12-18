locals {
  # Même projet réseau que le déploiement manuel : 6 subnets sur 2 AZ.
  az = slice(data.aws_availability_zones.available.names, 0, 2)
  subnets = {
    public_a = { cidr = "10.0.1.0/24",  az = local.az[0], tier = "public" }
    public_b = { cidr = "10.0.2.0/24",  az = local.az[1], tier = "public" }
    app_a    = { cidr = "10.0.11.0/24", az = local.az[0], tier = "app" }
    app_b    = { cidr = "10.0.12.0/24", az = local.az[1], tier = "app" }
    db_a     = { cidr = "10.0.21.0/24", az = local.az[0], tier = "db" }
    db_b     = { cidr = "10.0.22.0/24", az = local.az[1], tier = "db" }
  }
}

resource "aws_vpc" "lab" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = { Name = "vpc-flask-lab-tf" }
}

resource "aws_subnet" "tier" {
  for_each                = local.subnets
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.tier == "public"
  tags = { Name = "flask-${each.key}", Tier = each.value.tier }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "flask-lab-igw" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "flask-public-rt" }
}
resource "aws_route" "internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.igw.id
}
resource "aws_route_table_association" "public" {
  for_each       = toset(["public_a", "public_b"])
  subnet_id      = aws_subnet.tier[each.key].id
  route_table_id = aws_route_table.public.id
}
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "flask-private-local-only" }
}
resource "aws_route_table_association" "private" {
  for_each       = toset(["app_a", "app_b", "db_a", "db_b"])
  subnet_id      = aws_subnet.tier[each.key].id
  route_table_id = aws_route_table.private.id
}
