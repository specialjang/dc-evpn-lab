#!/usr/bin/env bash
# Step 6. 장애 실습 3가지. 각 시나리오 전후로 host1 -> host2 ping 결과를 results/에 남깁니다.
# 사용법: sudo ./scripts/fail-tests.sh <spine|link|rt>
set -u
P=clab-evpn-lab
OUT=results/step6-$1.txt
mkdir -p results; : > "$OUT"
log() { echo "### $*" | tee -a "$OUT"; }
pingtest() { docker exec $P-host1 ping -c 20 -i 0.2 192.168.100.2 2>&1 | tail -3 | tee -a "$OUT"; }

case "$1" in
  spine)   # Spine 1대 장애: ECMP 다른 경로로 계속 통신되는지
    log "장애 전"; pingtest
    # docker stop은 containerlab 링크(veth)까지 지워서 복구가 안 되므로, spine1의 두 포트를 내려 장비 장애를 흉내 냄
    log "spine1 장애 (eth1, eth2 down)"
    docker exec $P-spine1 ip link set eth1 down; docker exec $P-spine1 ip link set eth2 down
    sleep 3; pingtest
    docker exec $P-leaf1 vtysh -c "show ip route 10.0.0.12" | tee -a "$OUT"
    log "spine1 복구"
    docker exec $P-spine1 ip link set eth1 up; docker exec $P-spine1 ip link set eth2 up; sleep 15
    docker exec $P-leaf1 vtysh -c "show bgp summary" | tee -a "$OUT" ;;
  link)    # leaf1-spine1 링크 1개 down
    log "leaf1 eth1 down"; docker exec $P-leaf1 ip link set eth1 down
    sleep 3; pingtest
    docker exec $P-leaf1 vtysh -c "show ip route 10.0.0.12" | tee -a "$OUT"
    log "복구"; docker exec $P-leaf1 ip link set eth1 up ;;
  rt)      # route-target 오설정: 같은 VNI인데 통신이 끊기는지
    log "leaf2 RT를 65000:999로 변경"
    docker exec $P-leaf2 vtysh -c "conf t" -c "router bgp 65102" -c "address-family l2vpn evpn" \
      -c "vni 100" -c "no route-target import 65000:100" -c "route-target import 65000:999"
    sleep 5; pingtest
    docker exec $P-leaf2 vtysh -c "show evpn vni 100" | tee -a "$OUT"
    log "원복"
    docker exec $P-leaf2 vtysh -c "conf t" -c "router bgp 65102" -c "address-family l2vpn evpn" \
      -c "vni 100" -c "no route-target import 65000:999" -c "route-target import 65000:100"
    sleep 5; log "원복 후"; pingtest ;;
  *) echo "사용법: $0 <spine|link|rt>"; exit 1 ;;
esac
echo "결과: $OUT"
