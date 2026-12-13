terraform {
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.8.3"
    }
  }
}
provider "libvirt" {
  uri = "qemu:///system"
}
variable "cp_ram" { default = 2048 }
variable "worker_ram" { default = 1536 }
variable "cp_cpu" { default = 2 }
variable "worker_cpu" { default = 1 }
variable "workers" { default = 1 }
locals {
  nodes = { ks-cp = 10, ks-w1 = 11, ks-w2 = 12 }
}
resource "libvirt_pool" "lab" {
  name = "ks-pool"
  type = "dir"
  path = "/var/lib/libvirt/ks-pool"
}
resource "libvirt_network" "lab" {
  name      = "ks-net"
  mode      = "nat"
  addresses = ["192.168.160.0/24"]
  bridge    = "ks-br0"
  dhcp { enabled = false }
  dns { enabled = true }
}
resource "libvirt_volume" "base" {
  name   = "ks-base.qcow2"
  pool   = libvirt_pool.lab.name
  source = abspath("../state/ks-base.img")
  format = "qcow2"
}
resource "libvirt_volume" "disk" {
  for_each       = local.nodes
  name           = "${each.key}.qcow2"
  pool           = libvirt_pool.lab.name
  base_volume_id = libvirt_volume.base.id
  size           = 16106127360
  format         = "qcow2"
}
resource "libvirt_cloudinit_disk" "seed" {
  for_each       = local.nodes
  name           = "${each.key}.iso"
  pool           = libvirt_pool.lab.name
  user_data      = <<-YAML
 #cloud-config
 hostname: ${each.key}
 manage_etc_hosts: true
 users:
   - name: student
     shell: /bin/bash
     sudo: ALL=(ALL) NOPASSWD:ALL
     ssh_authorized_keys:
       - ${trimspace(file("../state/ks.key.pub"))}
 swap: {size: 0}
 packages: [qemu-guest-agent, python3, curl, ca-certificates]
 runcmd:
   - swapoff -a
   - systemctl enable --now qemu-guest-agent
 YAML
  network_config = <<-YAML
 version: 2
 ethernets:
   lab:
     match: {name: "en*"}
     addresses: [192.168.160.${each.value}/24]
     routes:
       - {to: default, via: 192.168.160.1}
     nameservers: {addresses: [192.168.160.1]}
 YAML
}
resource "libvirt_domain" "node" {
  lifecycle { ignore_changes = [type, fw_cfg_name, disk, cloudinit] }
  for_each = local.nodes
  name     = each.key
  memory   = each.value == 10 ? var.cp_ram : var.worker_ram
  vcpu     = each.value == 10 ? var.cp_cpu : var.worker_cpu
  running  = each.value <= 10 + var.workers
  cpu { mode = "host-passthrough" }
  cloudinit = libvirt_cloudinit_disk.seed[each.key].id
  disk { file = libvirt_volume.disk[each.key].id }
  network_interface { network_id = libvirt_network.lab.id }
}
output "workers" { value = var.workers }
output "inventory" {
  value = join("\n", [for name, n in local.nodes : "${name} ansible_host=192.168.160.${n}"])
}
resource "libvirt_volume" "cks" {
  for_each       = local.nodes
  name           = "${each.key}-cks.qcow2"
  pool           = libvirt_pool.lab.name
  base_volume_id = libvirt_volume.base.id
  size           = 16106127360
  format         = "qcow2"
}
