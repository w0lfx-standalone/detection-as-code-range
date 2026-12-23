output "vm_inventory" {
  value = {
    for name, cfg in var.vms : name => {
      mgmt_ip     = split("/", cfg.mgmt_ip)[0]
      wan_ip      = cfg.wan_ip != null ? split("/", cfg.wan_ip)[0] : null
      dmz_ip      = cfg.dmz_ip != null ? split("/", cfg.dmz_ip)[0] : null
      internal_ip = cfg.int_ip != null ? split("/", cfg.int_ip)[0] : null
      ssh_user    = "labadmin"
    }
  }
}
