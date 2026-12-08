#!/usr/bin/env bash
# Step 2~4 확인 명령을 한 번에 실행하고 결과를 results/ 폴더에 저장합니다.
# 사용법: sudo ./scripts/verify.sh
set -u
P=clab-evpn-lab
OUT=results
mkdir -p "$OUT"

run() { # run <파일명> <노드> <설명> <명령...>
  local file=$1 node=$2 desc=$3; shift 3
  { echo "### [$node] $desc"; echo "\$ $*"; docker exec "$P-$node" "$@" 2>&1; echo; } | tee -a "$OUT/$file"
}

rm -f "$OUT"/step*.txt

# Step 2. Underlay: eBGP + ECMP
run step2-underlay.txt leaf1 "BGP 세션" vtysh -c "show bgp summary"
run step2-underlay.txt leaf1 "BGP 테이블 (10.0.0.12 두 줄 = ECMP 후보)" vtysh -c "show ip bgp"
run step2-underlay.txt leaf1 "RIB (next-hop 2개 = ECMP 설치)" vtysh -c "show ip route 10.0.0.12"
run step2-underlay.txt leaf1 "Loopback 간 ping" ping -c 3 -I 10.0.0.11 10.0.0.12

# Step 3. Overlay: EVPN Type-3 (IMET) — VTEP끼리 서로를 발견
run step3-evpn-type3.txt leaf1 "VNI 상태" vtysh -c "show evpn vni"
run step3-evpn-type3.txt leaf1 "원격 VTEP 목록" vtysh -c "show evpn vni 100"
run step3-evpn-type3.txt leaf1 "EVPN 경로 (Type-3)" vtysh -c "show bgp l2vpn evpn route type multicast"

# Step 4. 호스트 통신과 EVPN Type-2 (MAC/IP)
run step4-host-type2.txt host1 "host1 -> host2 ping" ping -c 5 192.168.100.2
run step4-host-type2.txt leaf1 "MAC 테이블 (원격 MAC이 leaf2 VTEP 뒤에 있는지)" vtysh -c "show evpn mac vni 100"
run step4-host-type2.txt leaf1 "EVPN 경로 (Type-2)" vtysh -c "show bgp l2vpn evpn route type macip"

echo "결과 저장 위치: $OUT/"
