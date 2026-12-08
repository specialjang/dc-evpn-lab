# 실습 중 겪은 문제와 해결

| 문제 | 원인 | 해결 |
|---|---|---|
| `Failed to fetch http(s) resource: https://evpn-lab.clab.yml` | 현재 폴더에 토폴로지 파일이 없어 containerlab이 URL로 인식 | 압축 해제 시 폴더가 두 겹으로 생겨서, 파일이 있는 폴더로 이동 후 실행 |
| `No such container: clab-evpn-lab-leaf1` | 랩이 아직 배포되지 않음 | `sudo containerlab deploy -t evpn-lab.clab.yml` 먼저 실행 |
| `leaf1#`에서 `cd`, `docker`가 `Unknown command` | 라우터 CLI(vtysh) 안에서 리눅스 명령 입력 | `exit`로 Ubuntu 프롬프트로 나온 뒤 실행 |
| FRR 시작 시 `FD Limit ... stupidly large` | 단순 경고 | 무시 |
| `-I` 없이 Loopback ping 실패 | 출발지가 링크 주소(10.1.x.x)가 되는데, 링크 대역은 광고하지 않아 상대가 응답 경로를 모름 | `ping -I 10.0.0.11 10.0.0.12`처럼 출발지를 Loopback으로 지정 (의도된 설계) |
| 배포했는데 leaf에 IP·br100·vxlan100이 없고 BGP가 `Active`에 머묾 | 예전에 띄운 같은 이름(`clab-evpn-lab`)의 컨테이너가 WSL 재시작 때 Docker에 의해 자동으로 되살아나 있었고, 새 deploy가 그 컨테이너를 그대로 사용함. 되살아난 컨테이너에는 시작 명령(exec)과 인터페이스 설정이 다시 적용되지 않음 | `sudo containerlab destroy -t evpn-lab.clab.yml --cleanup` 후 `docker ps -a \| grep clab`으로 남은 컨테이너가 없는지 확인하고 다시 deploy. 실습이 끝나면 항상 destroy로 정리 |
| (추가로 겪은 문제를 여기에 기록) | | |

## 헷갈렸던 개념

**leaf1의 `show bgp summary`에 leaf2가 안 보이는 이유**
Leaf-Spine 구조에서는 Leaf끼리 직접 BGP를 맺지 않습니다. leaf1의 이웃은 Spine 2대뿐이고, leaf2의 정보는 Spine이 전달합니다.

**Spine은 같은 AS, Leaf는 각자 다른 AS인 이유**
eBGP는 받은 경로의 AS_PATH에 자기 AS가 있으면 버립니다(루프 방지). Leaf AS가 서로 다르면 leaf2가 leaf1의 경로(`65000 65101`)를 받아들이고, Spine AS가 같으면 Spine 사이를 되돌아가는 경로가 자동으로 차단됩니다. 두 Spine을 거치는 경로의 AS_PATH가 같아서 ECMP가 걸립니다.
