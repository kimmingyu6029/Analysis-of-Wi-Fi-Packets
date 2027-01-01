# Wi-Fi 패킷 분석 실험

활동 유형별 네트워크 트래픽이 패킷 수준에서 어떻게 다르게 나타나는지, 캡처 파일을 직접 분석해 확인하는 실험입니다. 측정일: 2026-07-22.

## 실험 설계

세 가지 활동을 흉내 낸 트래픽을 Cloudflare 속도 측정 엔드포인트로 각 3회씩 발생시키고, 동시에 패킷을 캡처했습니다.

| 활동 | 방식 | 평균 속도 | 평균 패킷 수 | 재전송률 | 평균 ACK RTT |
|---|---|---|---|---|---|
| 웹 브라우징 | 작은 요청 10회 | 약 1.43 Mbps | 1,051 | 0.16% | 6.15 ms |
| 1080p 영상 | 5MB 전송 | 약 4.90 Mbps | 4,176 | 2.87% | 9.79 ms |
| 파일 다운로드 | 5MB 전송 | 약 72.40 Mbps | 4,497 | 11.83% | 9.49 ms |

## 분석 방법

1. `run_experiment.ps1` — curl로 활동별 트래픽을 발생시키고 전송량·시간·속도를 CSV로 기록
2. Wireshark로 실험 구간 패킷 캡처 (`traffic_experiment.pcapng`)
3. `analyze_capture.ps1` — tshark로 TLS SNI가 `speed.cloudflare.com`인 TCP 스트림만 골라내고, 측정 시간 구간과 패킷을 대조해 패킷 수, 재전송, ACK RTT를 계산

애플리케이션 수준 측정값과 패킷 수준 측정값을 시간 기준으로 연결한 것이 이 실험의 핵심입니다.

## 파일 구성

- `run_experiment.ps1` — 트래픽 발생 및 측정
- `analyze_capture.ps1` — 캡처 분석 (tshark 필요)
- `traffic_experiment.pcapng` — 실험 캡처 원본
- `traffic_measurements.csv` — 활동별 측정 원본
- `traffic_packet_measurements.csv` — 패킷 분석 결합 결과
- `traffic_summary.csv`, `traffic_packet_summary.csv` — 활동별 요약

## 실행 환경

Windows PowerShell, curl, Wireshark(tshark). `analyze_capture.ps1`의 tshark 경로는 설치 위치에 맞게 수정해야 합니다.

## 한계

단일 Wi-Fi 환경에서 3회씩 측정한 결과로, 재전송률은 무선 환경과 측정 시점의 부하에 따라 달라집니다. 활동 시뮬레이션은 실제 브라우저·영상 플레이어의 동작을 단순화한 것입니다.
