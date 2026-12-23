version: 2
ethernets:
  mgmt:
    match:
      macaddress: "${mgmt_mac}"
    set-name: mgmt0
    addresses:
      - ${mgmt_ip}
    routes:
      - to: default
        via: 10.50.0.1
    nameservers:
      addresses:
        - 10.50.0.1
%{ if wan_ip != null ~}
  wan:
    match:
      macaddress: "${wan_mac}"
    set-name: wan0
    addresses:
      - ${wan_ip}
%{ if hostname != "edge-gw-ids" ~}
    routes:
      - to: 10.50.10.0/24
        via: 10.50.30.1
      - to: 10.50.20.0/24
        via: 10.50.30.1
%{ endif ~}
%{ endif ~}
%{ if dmz_ip != null ~}
  dmz:
    match:
      macaddress: "${dmz_mac}"
    set-name: dmz0
    addresses:
      - ${dmz_ip}
%{ if hostname != "edge-gw-ids" ~}
    routes:
      - to: 10.50.20.0/24
        via: 10.50.10.1
      - to: 10.50.30.0/24
        via: 10.50.10.1
%{ endif ~}
%{ endif ~}
%{ if int_ip != null ~}
  internal:
    match:
      macaddress: "${int_mac}"
    set-name: int0
    addresses:
      - ${int_ip}
%{ if hostname != "edge-gw-ids" ~}
    routes:
      - to: 10.50.10.0/24
        via: 10.50.20.1
      - to: 10.50.30.0/24
        via: 10.50.20.1
%{ endif ~}
%{ endif ~}
