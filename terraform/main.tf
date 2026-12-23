terraform {
  required_version = ">= 1.5.0"
  required_providers {
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "~> 0.8.3"
    }
  }
}

provider "libvirt" {
  uri = "qemu:///system"
}

resource "libvirt_pool" "range_pool" {
  name = "detection_range_pool"
  type = "dir"
  target {
    path = var.pool_path
  }
}

resource "libvirt_volume" "base_debian" {
  name   = "debian-12-base.qcow2"
  pool   = libvirt_pool.range_pool.name
  source = var.base_image_path
  format = "qcow2"
}

# mgmt net for ssh/ansible/pytest from host
resource "libvirt_network" "range_mgmt" {
  name      = "range_mgmt"
  mode      = "nat"
  domain    = "range.local"
  addresses = ["10.50.0.0/24"]
  autostart = false
  dhcp {
    enabled = false
  }
  dns {
    enabled = true
  }
}

# isolated l2 bridges so all cross-zone traffic goes through edge-gw-ids
resource "libvirt_network" "range_dmz" {
  name      = "range_dmz"
  mode      = "none"
  autostart = false
}

resource "libvirt_network" "range_internal" {
  name      = "range_internal"
  mode      = "none"
  autostart = false
}

resource "libvirt_network" "range_wan" {
  name      = "range_wan"
  mode      = "none"
  autostart = false
}

# cow overlay disks backed by the single debian image
resource "libvirt_volume" "vm_disk" {
  for_each       = var.vms
  name           = "${each.key}.qcow2"
  pool           = libvirt_pool.range_pool.name
  base_volume_id = libvirt_volume.base_debian.id
  format         = "qcow2"
  size           = 8589934592
}

resource "libvirt_cloudinit_disk" "vm_init" {
  for_each = var.vms
  name     = "${each.key}-cloudinit.iso"
  pool     = libvirt_pool.range_pool.name

  user_data = templatefile("${path.module}/cloud_init.cfg", {
    hostname       = each.key
    ssh_public_key = trimspace(file(pathexpand(var.ssh_public_key_path)))
  })

  network_config = templatefile("${path.module}/network_config.cfg.tpl", {
    hostname = each.key
    mgmt_ip  = each.value.mgmt_ip
    mgmt_mac = each.value.mgmt_mac
    wan_ip   = each.value.wan_ip
    wan_mac  = each.value.wan_mac
    dmz_ip   = each.value.dmz_ip
    dmz_mac  = each.value.dmz_mac
    int_ip   = each.value.int_ip
    int_mac  = each.value.int_mac
  })
}

resource "libvirt_domain" "vm" {
  for_each = var.vms
  name     = each.key
  memory   = each.value.memory_mb
  vcpu     = each.value.vcpu

  cloudinit = libvirt_cloudinit_disk.vm_init[each.key].id

  disk {
    volume_id = libvirt_volume.vm_disk[each.key].id
  }

  network_interface {
    network_id = libvirt_network.range_mgmt.id
    mac        = each.value.mgmt_mac
  }

  dynamic "network_interface" {
    for_each = each.value.wan_ip != null ? [1] : []
    content {
      network_id = libvirt_network.range_wan.id
      mac        = each.value.wan_mac
    }
  }

  dynamic "network_interface" {
    for_each = each.value.dmz_ip != null ? [1] : []
    content {
      network_id = libvirt_network.range_dmz.id
      mac        = each.value.dmz_mac
    }
  }

  dynamic "network_interface" {
    for_each = each.value.int_ip != null ? [1] : []
    content {
      network_id = libvirt_network.range_internal.id
      mac        = each.value.int_mac
    }
  }

  console {
    type        = "pty"
    target_port = "0"
    target_type = "serial"
  }

  graphics {
    type        = "spice"
    listen_type = "address"
    autoport    = true
  }
}
