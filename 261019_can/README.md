# CAN UVM 검증

기본 조건은 80 MHz, 500 kbit/s, sample point 87.5%입니다.
BRP=9, TSEG1=13, TSEG2=2, SJW=1을 사용합니다.
표준 CAN(11-bit ID, IDE=0), DLC 0..8의 data/remote frame을 대상으로 합니다.

## 실행

```bash
cd /home/pedu34/workspace/261019_can
make smoke       # 단일 프레임
make             # 정상 송수신: directed 216 + random 100
make fault       # 오류·복구·독립 serial source·타이밍·상태별 reset 검증
make unit        # TX/RX parser/bit timing의 공개 포트 단위 검증
make regression  # 정상 + 오류 + 물리 노드 역할 교환 + 통합 URG 보고서
```

```bash
make TEST=can_full_cov_test SEED=42 NUM_RANDOM=200
make report TEST=can_full_cov_test SEED=42
make regression SEED=42 NUM_RANDOM=200
```

Makefile은 기존 랩 VCS 설치 및 `/tools/synopsys/env/env_tools.csh`의 라이선스 설정을 이용합니다.
다른 머신에서는 `VCS_HOME`, `VCS`, `SNPSLMD_LICENSE_FILE`을 지정하세요.
`make run`은 이미 컴파일된 실행 파일을 사용합니다. `make simv`는 먼저 컴파일합니다.

통합 보고서: `build/report_all/dashboard.html`
기능 covergroup/cross: `build/report_all/groups.html`
별도 모듈 단위 보고서: `build/report_unit/dashboard.html`
남은 RTL 미실행 라인: `build/report_all/coverage_remaining.json`

`+WAVES`로 VCD를 저장하려면 `make run SIM_ARGS=+WAVES`를 사용합니다.
Verdi는 X11을 사용할 수 있는 터미널에서 다음처럼 실행합니다.

```bash
verdi -dbdir build/simv.daidir -ssf can.vcd &
```

## 구조와 비교

- `tb_top`: 두 `can_controller`와 dominant-0 공통 버스.
- TX active agent: sequencer, driver, TX monitor.
- RX passive agent: RX monitor.
- Scoreboard: 요청 원본과 실제 TX 입력을 비교한 뒤 RX 결과를 비교합니다.
- 수신 누락/초과, 큐 잔류, 0건 실행, mismatch는 실패입니다.
- Payload는 MSB-first (`[63:56]`가 첫 바이트)이며 DLC에 해당하는 바이트만 비교합니다.
- RTR와 DLC=0에는 payload가 없습니다.
- 정상 기능 coverage는 scoreboard를 통과한 수신 프레임만 샘플링합니다.
- `can_control_if`는 peer 자극, 버스 오류 주입, 타이밍 설정, 진단 관측용 TB interface입니다.
- `+SWAP_NODES`는 논리 역할 A/B를 교환합니다. 두 물리 인스턴스를 양쪽 역할로 검증합니다.
- DUT 내부 FSM/카운터는 관찰만 합니다. 내부 register/state를 force해서 coverage를 채우지 않습니다.

`can_fault_test`는 의도적으로 버려지는 오류 프레임과 reset이 많아 정상 env의 FIFO scoreboard 대신
시나리오별 수신 횟수·데이터·에러 카운터·상태·복구 조건을 직접 검사합니다.
이 테스트의 reverse coverage 역시 수신 결과를 확인한 뒤 샘플링합니다.

## 검사 목록

- 초기 하드웨어 reset, 전송 중 하드웨어/software reset 및 재전송.
- 두 송신자의 동시 요청, ID 우선순위 중재, 패배한 요청의 재시도 및 TEC 불변.
- ACK 누락, TEC 증가, retry backoff, 상대 노드 복귀 후 성공.
- error-active/passive, TEC>=256 bus-off 진입, recessive bus에서 복구 및 새 전송.
- SOF/arbitration/control/data/CRC/CRC delimiter/ACK delimiter/EOF/stuff 필드 RX-pin bit fault와 retry.
- 독립 serial BFM으로 생성한 정상 CAN CRC/stuffing 프레임 수신.
- CRC/stuff/CRC delimiter/ACK delimiter/EOF 오류 프레임 거부.
- RX 각 필드(ID/RTR/IDE/R0/DLC/DATA/CRC/CRC delimiter)의 stuff 오류.
- REC=255 포화에서 동일 오류 반복, 정상 수신 후 REC=127 복귀.
- error flag mismatch, error delimiter/IFS/backoff 도중 dominant bus 교란.
- dominant bus에서 integration 대기, 짧은 SOF glitch 거부.
- TX 17개 상태에서 hardware reset, RX 17개 상태에서 software reset, 동시 reset.
- BRP={9,31,32,255}, TSEG1={1,6,13,16}, TSEG2={1,2,8}: 48가지 조합.
  전송 성공뿐 아니라 bit tick 주기와 sample tick 위치를 독립 계산값과 비교합니다.
  일부 조합은 1 Mbit/s보다 빠르며 디지털 RTL 경계값 검사에 사용합니다.
- SJW 1..4에서 serial source ±1/160 클록 편차, SJW-clamped phase jitter.

타이밍 변경은 reset과 함께 수행합니다. live frame 중 설정 변경은 정상 동작으로 가정하지 않습니다.
BRP=0/1과 매우 짧은 segment 조합에서 발견된 고속 통신 실패는 정상 CAN 속도 범위 밖이므로
해당 구성을 지원한다고 주장하지 않습니다.

## Covergroup / cross

| 항목 | bins |
|---|---:|
| ID(4분류) × DLC(0..8) × RTR | 72 |
| DLC × 유효 데이터 패턴(00/FF/55/AA/기타) | 40 |
| ID × 유효 데이터 패턴 | 20 |
| BRP × TSEG1 × TSEG2 | 48 |
| RX 오류 필드 × REC 정상/포화 상태 | 16 |
| 오류·복구 시나리오 | 30 |
| TX/RX reset domain × state | 34 |

패턴 관련 cross는 data frame이면서 DLC>0일 때만 샘플링합니다.
시나리오 검사가 실패하면 해당 시나리오 coverage를 샘플링하지 않습니다.
미달 coverage는 UVM_ERROR를 발생시킵니다. 숫자를 맞추기 위한 RTL coverage exclusion은 적용하지 않습니다.

## Assertion

`can_protocol_checks.sv`를 각 물리 controller에 bind하여 다음을 검사합니다.

- reset 해제 후 TX/ready/frame_done에 X가 없음.
- pending request가 있으면 ready를 광고하지 않음.
- valid && ready 다음 클록에 busy 진입.
- ready를 기다리는 동안 요청 필드 유지.
- 완료 RX의 DLC/IDE가 지원 범위에 있음.
- 유효 payload 밖 RX 바이트가 0으로 정렬됨.

Assertion 실패는 `$fatal`로 종료합니다. UVM_ERROR/FATAL 또는 성공 요약 누락도
`scripts/run_checked.py`가 실패 종료 코드로 변환합니다.

## RTL 수정

- `can_tx.v`: SOF 대기 중인 pending 요청이 있어도 ready가 올라가던 문제를 수정했습니다.
- `tq_gen.v`: 8-bit BRP 입력에 비해 5-bit였던 카운터를 8-bit로 수정했습니다.
  BRP 32 및 255 설정에서 bit 주기와 통신을 실제 검증합니다.

## Coverage closure의 현재 한계

기능 bin/cross 100%와 RTL LINE/COND/TOGGLE/FSM/BRANCH 100%는 다릅니다.
통합 URG 보고서의 실제 수치를 기준으로 판단하세요.
`coverage_remaining.json`은 미실행 RTL 라인을 숨기지 않고 보존합니다.

예를 들어 `align_rx_data_msb`의 DLC=0 분기는 현재 호출 경로에서는 사용되지 않습니다.
RX_DLC가 DLC=0 또는 RTR를 RX_CRC로 보내므로 RX_DATA의 해당 함수 호출에 도달하지 않습니다.
RX_SOF의 stuff-error 처리 및 FSM default 경로 등도 도달성 검토가 필요합니다.
이런 후보를 검증 없이 exclusion 처리하지 않았으며, 모든 미달 분기가 불가능하다고 증명한 상태도 아닙니다.

남은 범위에는 미실행 예외 분기와 일부 FSM transition/condition 조합의 도달성 분석이 있습니다.
IDE=1 확장 프레임/CAN FD, 외부 노드의 모든 오류 행동, 모든 물리 계층 조건이나 모든 oscillator 조합을
이 환경이 검증했다고 주장하지 않습니다. UVM 라이브러리와 TB control 자체의 coverage도 전체 dashboard
집계에 포함될 수 있으므로 DUT/모듈 항목을 따로 확인하세요.

## 최종 실행 결과 (2026-12-08)

- 정상 송수신: 316/316 PASS.
- 오류/복구 검증: 기본/역할 교환 각각 499 checks, FAIL=0.
- 별도 모듈 단위 검증: 809 checks, FAIL=0.
- UVM_ERROR/FATAL 및 DUT assertion 실패: 0.
- 5개 기능 covergroup과 모든 정의된 cross: 100%.
- 두 물리 DUT의 통합 지표: LINE 96.60%, COND 94.85%, TOGGLE 94.16%,
  FSM 98.15%, BRANCH 94.74%, 추가 ASSERT 100%.

통합 미실행 30개 소스 라인 중 28개는 별도 모듈 포트 단위 테스트로 확인했습니다.
나머지는 RX alignment 함수의 DLC=0 분기와 TX_IFS의 neither-success-nor-pending 분기입니다.
정확한 근거와 현재 한계는 `COVERAGE_CLOSURE.md`에 기록했습니다.
이 결과를 전체 조건/토글 및 모든 CAN 기능의 100% 검증으로 해석해서는 안 됩니다.
