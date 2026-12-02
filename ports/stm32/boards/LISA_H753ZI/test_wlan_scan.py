"""Scan for nearby access-points."""

import time
from network import WLAN

wlan = WLAN(WLAN.IF_STA)

# Set firmware paths BEFORE activating, required for filesystem loading
#try:
#    wlan.config(wifi_fw='/flash/wifi_fw.bin', nvram='/flash/nvram.bin', clm='/flash/clm.bin')
#except ValueError:
#    pass

wlan.active(False)
print(f"{wlan.active()=}")
wlan.active(True)
print(f"{wlan.active()=}")
# wlan.config(antenna=0)

print("Start scanning ...")
ap_list = set()
for _ in range(5):
    time.sleep(1)
    for ap in wlan.scan():
        ap_list.add(ap[0].decode())

print(", ".join(ap_list))
print(len(ap_list) > 0)
