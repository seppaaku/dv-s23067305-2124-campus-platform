output "instance_id" {
  value = aws_instance.node.id
}

output "public_ip" {
  value = aws_eip.node.public_ip
}

output "private_ip" {
  value = aws_instance.node.private_ip
}

output "ami_id" {
  value = aws_instance.node.ami
}
