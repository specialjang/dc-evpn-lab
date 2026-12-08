# EVPN-VXLAN Leaf-Spine 데이터센터 네트워크 Test-Bed

containerlab과 FRRouting으로 Spine 2대, Leaf 2대 구조의 데이터센터 네트워크를 직접 구성하고, eBGP 언더레이와 BGP EVPN 오버레이로 서로 다른 Leaf에 붙은 두 호스트를 같은 L2(VNI 100)로 연결한 개인 실습입니다. 장애 상황 3가지를 일부러 만들어 이중화와 설정 오류가 통신에 어떤 영향을 주는지 확인했습니다.

> 통신사 전송망(OTN/ROADM/PTN)과 OSPF 관리망을 운영한 경험을 데이터센터 네트워크로 넓히기 위해 진행한 학습 프로젝트입니다. 실무 운영 환경이 아닌 개인 실습 환경입니다.

## 토폴로지

```mermaid
graph TD
  S1["spine1<br/>AS 65000<br/>lo 10.0.0.1"]
  S2["spine2<br/>AS 65000<br/>lo 10.0.0.2"]
  L1["leaf1 (VTEP)<br/>AS 65101<br/>lo 10.0.0.11"]
  L2["leaf2 (VTEP)<br/>AS 65102<br/>lo 10.0.0.12"]
  H1["host1<br/>192.168.100.1"]
  H2["host2<br/>192.168.100.2"]
  S1 --- L1
  S1 --- L2
  S2 --- L1
  S2 --- L2
  L1 --- H1
  L2 --- H2
  H1 -. "VXLAN VNI 100 (같은 L2)" .- H2
```

| 링크 | Spine 쪽 | Leaf 쪽 |
|---|---|---|
| spine1 eth1 – leaf1 eth1 | 10.1.1.0/31 | 10.1.1.1/31 |
| spine1 eth2 – leaf2 eth1 | 10.1.1.2/31 | 10.1.1.3/31 |
| spine2 eth1 – leaf1 eth2 | 10.1.2.0/31 | 10.1.2.1/31 |
| spine2 eth2 – leaf2 eth2 | 10.1.2.2/31 | 10.1.2.3/31 |

## 설계 포인트

| 항목 | 선택 | 이유 |
|---|---|---|
| Underlay | eBGP, Loopback(/32)만 광고 | VXLAN 터널은 Loopback(VTEP)끼리 맺으므로 링크 대역은 광고할 필요가 없음 |
| AS 번호 | Spine은 같은 AS(65000), Leaf는 각자 다른 AS | Leaf끼리는 서로 경로를 받아들이고, Leaf→Spine→Leaf→Spine으로 되돌아가는 경로는 AS_PATH 루프 검사로 자동 차단 |
| 이중화 | `maximum-paths 2` (ECMP) | Spine 2대를 거치는 경로의 AS_PATH 길이가 같아 두 경로를 동시에 사용, Spine 1대 장애 시에도 통신 유지 |
| Overlay | BGP EVPN, VNI 100, RT 65000:100 | 어떤 MAC이 어느 Leaf 뒤에 있는지 BGP로 자동 배포 (Type-2), VTEP끼리 서로를 자동 발견 (Type-3) |
| Spine 역할 | `attribute-unchanged next-hop` | Spine은 EVPN 경로를 전달만 하고 next-hop(VTEP 주소)을 바꾸지 않음 |

## 실행 방법

환경: Windows WSL2(Ubuntu 24.04), Docker, containerlab, 이미지 `quay.io/frrouting/frr:10.1.1`, `alpine:3.20`

```bash
git clone <이 저장소 주소> && cd dc-evpn-lab
sudo containerlab deploy -t evpn-lab.clab.yml     # 랩 배포
sudo ./scripts/verify.sh                         # Step 2~4 확인, 결과는 results/에 저장
sudo ./scripts/capture-vxlan.sh                  # Step 5 VXLAN 패킷 캡처 (pcap)
sudo ./scripts/fail-tests.sh spine               # Step 6 장애 실습 (spine | link | rt)
sudo containerlab destroy -t evpn-lab.clab.yml   # 정리
```

## 확인 결과

각 단계의 실제 출력은 `results/` 폴더에 그대로 남겼습니다.

| 단계 | 확인한 것 | 확인 명령 | 결과 |
|---|---|---|---|
| 1. BGP 세션 | Leaf마다 Spine 2대와 IPv4·EVPN 세션 Established | `show bgp summary` | leaf1–spine1/spine2 IPv4 Unicast·L2VPN EVPN 모두 Established, 각 PfxRcd 2 ([step2](results/step2-underlay.txt)) |
| 2. Underlay ECMP | 10.0.0.12 경로가 Spine 2대를 통해 두 개(`*>`, `*=`) | `show ip bgp`, `show ip route 10.0.0.12` | 10.0.0.12/32가 `*>`(spine1), `*=`(spine2) 두 경로, RIB에 next-hop 10.1.1.0·10.1.2.0 둘 다 설치. Loopback 간 ping 3/3 성공 ([step2](results/step2-underlay.txt)) |
| 3. EVPN Type-3 | leaf1이 leaf2(10.0.0.12)를 원격 VTEP으로 자동 등록 | `show evpn vni 100`, `show bgp l2vpn evpn route type multicast` | VNI 100 Remote VTEP 10.0.0.12 (flood: HER) 자동 등록. Type-3 경로를 spine 2대 경유로 수신, next-hop은 leaf2 VTEP 그대로 유지 ([step3](results/step3-evpn-type3.txt)) |
| 4. EVPN Type-2 | host1→host2 ping 성공, host2 MAC이 leaf2 VTEP 뒤에 학습됨 | `ping`, `show evpn mac vni 100` | host1→host2 ping 5/5 성공. host2 MAC(aa:c1:ab:ff:6f:80)이 remote, VTEP 10.0.0.12로 학습되고, Type-2 경로를 spine 2대 경유로 수신 ([step4](results/step4-host-type2.txt)) |
| 5. 패킷 캡처 | Spine 구간에서 UDP 4789 + VNI 100 헤더 안에 ICMP가 실려 감 | tcpdump → Wireshark | 바깥 10.0.0.11:55546 → 10.0.0.12:4789 UDP, VXLAN flags [I] VNI 100, 안쪽 192.168.100.1 → .2 ICMP echo. 바깥 IP 길이 134 = 안쪽 84 + VXLAN 캡슐화 50바이트 ([pcap](results/vxlan-spine1-eth1.pcap)) |

## 장애 실습

| 시나리오 | 예상 | 실제 결과 | 원인 확인 방법 |
|---|---|---|---|
| spine1 장애 (포트 2개 down) | ECMP 한쪽만 빠지고 spine2로 통신 유지 | 장애 3초 후 ping 20/20 성공(0% loss), 10.0.0.12 next-hop이 10.1.2.0(spine2) 1개로 줄어듦. 복구 후 spine1 세션 재수립 확인 ([결과](results/step6-spine.txt)) | `show ip route 10.0.0.12`에서 next-hop 1개로 줄어듦 |
| leaf1–spine1 링크 1개 down | 같은 원리로 다른 Spine 경로로 유지 | ping 20/20 성공(0% loss), next-hop이 eth2(spine2) 1개로 줄어듦 ([결과](results/step6-link.txt)) | `show ip route 10.0.0.12` |
| leaf2 route-target 오설정 (65000:999) | 같은 VNI인데 통신 끊김 | ping 20/20 실패(100% loss). 링크·BGP 세션은 정상인데 leaf2에 `No remote VTEPs known for this VNI` 표시 ([결과](results/step6-rt.txt)) | `show evpn vni 100`에서 원격 VTEP이 사라짐 |

## 배운 점

- Spine 1·2가 이중화돼 있어서 Spine 한 대가 고립돼도 통신에는 문제가 없었다. 다만 그동안은 이중화가 깨진 상태로 운영되는 것이므로, 빠른 복구는 필요해 보인다.
- Leaf 링크가 다운된 상태에서도 ping 손실은 없었다.
- route-target이 틀어지면 원격 VTEP 등록이 빠지면서 통신이 끊겼고, RT를 바로잡아 VTEP이 다시 등록되게 해야 복구됐다. 장애를 볼 때는 물리 영역 → BGP → EVPN 순으로 하나씩 확인해야 한다는 것을 알았다.

> 장애 실습의 ping은 장애를 낸 뒤 3초 후에 측정해서, 경로가 바뀌는 순간의 손실과 전환 시간은 측정하지 않았습니다.

## 기존 경험과의 연결

| 데이터센터 | 통신사 전송망에서 대응되는 개념 |
|---|---|
| BGP (Underlay/Overlay 경로 교환) | OSPF 관리망 경로 교환 |
| VXLAN 터널 | PTN 터널/PW: 여러 국사를 지나도 하나의 회선처럼 보임 |
| EVPN (MAC/IP 자동 배포) | EMS가 경로를 계산해 장비에 내려 주는 방식 |
| ECMP 이중화 | 보호 절체(APS)와 비슷한 목적이지만, 평소에도 두 경로를 함께 사용 |

## 폴더 구성

```
evpn-lab.clab.yml      containerlab 토폴로지
configs/               노드별 FRR 설정 (frr.conf, daemons, vtysh.conf)
scripts/verify.sh      Step 2~4 확인 및 결과 저장
scripts/capture-vxlan.sh  Step 5 VXLAN 캡처
scripts/fail-tests.sh  Step 6 장애 실습
results/               실행 결과 원본
docs/troubleshooting.md  실습 중 겪은 문제와 해결
```
