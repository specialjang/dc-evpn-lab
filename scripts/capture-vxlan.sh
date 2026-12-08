#!/usr/bin/env bash
# Step 5. spine1 eth1에서 VXLAN(UDP 4789) 패킷을 캡처해 pcap으로 저장합니다.
# 저장된 파일은 Windows의 Wireshark로 열어 VXLAN 헤더(VNI 100)와 안쪽 ICMP를 확인합니다.
# 사용법: sudo ./scripts/capture-vxlan.sh   (WSL에 tcpdump 필요: sudo apt install -y tcpdump)
set -eu
OUT=results/vxlan-spine1-eth1.pcap
mkdir -p results
NS=clab-evpn-lab-spine1
ip netns exec "$NS" timeout 15 tcpdump -ni eth1 -w "$OUT" udp port 4789 &
sleep 2
docker exec clab-evpn-lab-host1 ping -c 5 192.168.100.2 || true
wait || true
echo "저장: $OUT  (Windows 탐색기에서 \\\\wsl\$ 경로로 열 수 있음)"
