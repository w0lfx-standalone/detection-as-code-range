variable "base_image_path" {
  type    = string
  default = "/mnt/Fast_data/vm-images/debian-12-genericcloud-amd64.qcow2"
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/lab_ed25519.pub"
}

variable "pool_path" {
  type    = string
  default = "/var/lib/libvirt/images/range-pool"
}

variable "vms" {
  type = map(object({
    memory_mb = number
    vcpu      = number
    mgmt_ip   = string
    mgmt_mac  = string
    wan_ip    = optional(string)
    wan_mac   = optional(string)
    dmz_ip    = optional(string)
    dmz_mac   = optional(string)
    int_ip    = optional(string)
    int_mac   = optional(string)
  }))
  default = {
    edge-gw-ids = {
      memory_mb = 1536
      vcpu      = 2
      mgmt_ip   = "10.50.0.10/24"
      mgmt_mac  = "52:54:00:50:00:10"
      wan_ip    = "10.50.30.1/24"
      wan_mac   = "52:54:00:50:30:01"
      dmz_ip    = "10.50.10.1/24"
      dmz_mac   = "52:54:00:50:10:01"
      int_ip    = "10.50.20.1/24"
      int_mac   = "52:54:00:50:20:01"
    }
    dmz-web = {
      memory_mb = 768
      vcpu      = 1
      mgmt_ip   = "10.50.0.11/24"
      mgmt_mac  = "52:54:00:50:00:11"
      dmz_ip    = "10.50.10.10/24"
      dmz_mac   = "52:54:00:50:10:10"
    }
    internal-db = {
      memory_mb = 768
      vcpu      = 1
      mgmt_ip   = "10.50.0.12/24"
      mgmt_mac  = "52:54:00:50:00:12"
      int_ip    = "10.50.20.10/24"
      int_mac   = "52:54:00:50:20:10"
    }
    red-attacker = {
      memory_mb = 1024
      vcpu      = 1
      mgmt_ip   = "10.50.0.13/24"
      mgmt_mac  = "52:54:00:50:00:13"
      wan_ip    = "10.50.30.50/24"
      wan_mac   = "52:54:00:50:30:50"
    }
  }
}
