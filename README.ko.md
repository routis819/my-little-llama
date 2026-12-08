# `my-little-llama` 사용 및 설정 가이드

> 언어: [English (원본)](README.md) | **한국어 (번역)**
> 이 문서는 영문 원본([README.md](README.md))의 한국어 번역입니다. 내용이 다를 경우 영문 원본을 기준으로 합니다.

<p align="center"><img src="assets/my-little-llama.jpg" alt="my-little-llama" width="420" /></p>

`my-little-llama`는 `llama.cpp`의 `llama-server`를 선언적 Scheme 설정 파일(`config.scm`)로 관리하고 실행하는 GNU Guile 3 기반 CLI 런처입니다.

## 1. 개요

- **단일 파일 · 무외부 의존성**: GNU Guile 3.0 기본 패키지만으로 동작합니다(`guile-json` 등 외부 Scheme 라이브러리 불필요).
- **데이터 전용 Scheme 설정**: `config.scm`은 코드로 평가하지 않고 `read`로 순수 데이터(alist)만 읽습니다. `;` 주석을 사용할 수 있습니다.
- **단일 모델 & Router Mode 지원**:
  - 단일 모델 직접 실행(`run <model>` 또는 `<model>`)
  - `llama-server` 내장 Router Mode용 `models.ini` 동적 생성 및 실행(`router`, `render-preset`)
- **Hugging Face 캐시 자동 해석 및 허용적 업데이트**:
  - `HF_HOME` 캐시(`refs/<ref>` → `snapshots/<rev>`)에서 모델 GGUF와 `mmproj` 경로를 자동으로 찾습니다.
  - `run`/`router` 시작 시 `hf` CLI가 있으면 최신 리비전으로 업데이트를 시도하고, `hf`가 없거나 업데이트에 실패하면 경고만 출력한 뒤 로컬 캐시로 폴백합니다.
- **엄격한 경로 검증**: `HF_HOME`, 설정 파일, 환경변수 확장에 필요한 값이 누락되면 즉시 non-0 종료합니다.

## 2. 요구사항 및 설치

### 필수 소프트웨어

- **GNU Guile 3.0+** (`guile-3.0`, `guile3.0`, 또는 `guile` 바이너리)
  - Ubuntu 24.04: `sudo apt update && sudo apt install guile-3.0`
  - CentOS / RHEL 계열: `sudo dnf install guile30`
- **`llama-server`** (`PATH`에 있거나 `config.scm`의 `binary`로 경로 지정)

### 선택 소프트웨어

- **Hugging Face CLI (`hf`)**: `huggingface_hub` CLI가 `PATH`에 있으면 시작 전 모델 업데이트 및 `update` 명령을 사용할 수 있습니다. 없어도 로컬 캐시만으로 `run`/`router`/`list`/`check`가 동작합니다.

### 배치 및 심볼릭 링크

```bash
# 실행 파일 연결 (예: ~/.local/bin 이 PATH에 포함된 경우)
mkdir -p ~/.local/bin
ln -sfn /path/to/my-little-llama/bin/my-little-llama ~/.local/bin/my-little-llama

# 예제 설정 파일을 XDG_CONFIG_HOME으로 복사
mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/my-little-llama"
cp /path/to/my-little-llama/examples/config.scm "${XDG_CONFIG_HOME:-$HOME/.config}/my-little-llama/config.scm"

# HF_HOME 설정 (필수)
export HF_HOME=/path/to/huggingface-cache
```

## 3. 환경변수 및 경로 탐색 규칙

`my-little-llama`는 코드에 머신 의존 경로를 하드코딩하지 않으며, 모든 경로를 CLI 옵션·환경변수·XDG/POSIX 표준 변수로 해석합니다.

### 필수 환경변수

| 변수 | 용도 | 미설정 시 동작 |
| --- | --- | --- |
| `HF_HUB_CACHE` | Hugging Face hub 디렉터리 직접 지정 (선택, `HF_HOME`보다 우선) | 미설정 시 `$HF_HOME/hub` 사용 |
| `HF_HOME` | Hugging Face 캐시 루트 (`$HF_HOME/hub` 포함, `HF_HUB_CACHE` 미설정 시 필수) | 즉시 exit `1` |
| `config.scm` / `ld-library-paths` 내부 `$VAR` 또는 `${VAR}` | 예: `"$HOME/.local/lib"` (`$$`는 리터럴 `$`로 이스케이프) | 해당 변수가 비어 있거나 미설정이면 exit `1` |

### 설정 파일 탐색 순서 (`config.scm`)

1. CLI 옵션 `-c PATH` 또는 `--config PATH` (`--config=PATH`)
2. 환경변수 `MY_LITTLE_LLAMA_CONFIG`
3. `$XDG_CONFIG_HOME/my-little-llama/config.scm`
4. `$HOME/.config/my-little-llama/config.scm`

위 경로를 찾을 수 없거나 읽기 권한이 없으면 exit `1`로 종료합니다.

### Router 프리셋 출력 경로 탐색 순서 (`models.ini`)

`router` 실행 시 `models.ini`를 생성하는 기본 위치는 다음 우선순위를 따릅니다.

1. CLI 옵션 `--preset-out PATH` (`--preset-out=PATH`)
2. `$XDG_RUNTIME_DIR/my-little-llama/models.ini`
3. `$XDG_CACHE_HOME/my-little-llama/models.ini`
4. `$HOME/.cache/my-little-llama/models.ini`

## 4. 설정 방법 (`config.scm`)

`config.scm`은 **단일 루트 연관 리스트(alist)** 하나로 작성합니다. 파일이 비어 있거나 루트 표현식 뒤에 추가 S-expression이 있으면 오류로 처리합니다.

### 최상위 키

| 키 | 타입 | 기본값 | 설명 |
| --- | --- | --- | --- |
| `version` | 정수 | 선택 | 설정 스키마 버전 (`1`) |
| `binary` | 문자열 | `"llama-server"` | 실행할 `llama-server` 바이너리명 또는 경로 |
| `hf-binary` | 문자열 | `"hf"` | Hugging Face CLI 바이너리명 또는 경로 |
| `auto-update` | 불리언 | `#t` | `run`/`router` 시작 시 `hf`로 자동 업데이트 시도 여부 (`#f`면 비활성화) |
| `ld-library-paths` | 문자열 리스트 | `()` | `LD_LIBRARY_PATH` 앞에 추가할 디렉터리 목록 (`$VAR` 확장 지원) |
| `server` | alist | `()` | `run`과 `router` 모두에 공통 적용되는 서버 플래그 (`host`, `port`, `timeout`, `metrics`, `no-webui` 등) |
| `router` | alist | `()` | `router` 실행 시 추가로 전달되는 플래그 (`models-max`, `sleep-idle-seconds` 등) |
| `defaults` | alist | `()` | 모든 모델에 공통 적용되는 모델 실행 옵션. `render-preset`/`router`에서는 모든 모델이 공유하는 항목만 `[*]` 전역 섹션으로 승격됨 |
| `models` | alist (필수) | 없음 | 모델 키(문자열)와 모델 설정 alist의 목록 |

### 모델별 키 (`models` 각 항목 내부)

| 키 | 타입 | 필수 | 설명 |
| --- | --- | --- | --- |
| 문자열 키 (car) | 문자열 | 예 | CLI에서 지정하는 모델 이름 (예: `"gemma-4-26b-a4b"`) |
| `hf-repo` | 문자열 | 예 | Hugging Face 리포지토리 ID (`"<org>/<repo>"`) |
| `hf-ref` | 문자열 | 아니오 | 사용할 브랜치/태그 ref 이름 또는 40자리 커밋 SHA (기본값: `"main"`) |
| `model-file` | 문자열 | 예 | 스냅샷 내에서 찾을 GGUF 파일명 또는 스냅샷 기준 상대 경로(분할 모델은 `00001-of-0000N` 파일 지정) |
| `mmproj-file` | 문자열 / `#f` | 아니오 | 멀티모달 프로젝터 GGUF 파일명 또는 상대 경로 (생략 또는 `#f`면 미사용) |
| `model-draft-file` | 문자열 / `#f` | 아니오 | `--model-draft` / `model-draft`로 전달할 draft/MTP GGUF 파일명 또는 상대 경로 (생략 또는 `#f`면 미사용) |
| `alias` | 문자열 | 아니오 | `llama-server --alias` 및 `models.ini`의 중복 없는 섹션 이름 (미지정 시 모델 키 사용) |
| `hf-include` | 문자열 리스트 | 아니오 | `hf download` 시 자동 추론되는 `--include` 글로브 목록 대신 직접 지정할 패턴 목록 |
| `options` | alist | 아니오 | 해당 모델에만 적용할 `llama-server` 옵션 (`defaults`를 덮어씀) |

### 옵션 값 매핑 규칙 (CLI 플래그 & `models.ini`)

`config.scm`은 코드로 평가하지 않고 `read`로 데이터만 읽으므로 `none`, `null`, `()` 앞에 `'`(quote)를 붙이지 **않아야** 합니다. `server`, `router`, `defaults`, `options` 내부의 `(key . value)` 쌍은 다음과 같이 변환됩니다.

| Scheme 값 | CLI 인자 (`run` / `router`) | `models.ini` (`router` / `render-preset`) |
| --- | --- | --- |
| `#t` | `--<key>` | `<key> = true` |
| `#f`, `none`, `null` | 생략 (`defaults` 값 해제 용도) | 해당 모델 섹션에서 생략 (`defaults` 항목이면 `[*]` 승격 제외) |
| 문자열 또는 숫자 | `--<key> <value>` | `<key> = <value>` |
| 리스트 `(a b ...)` | `--<key> a --<key> b ...` | 원소 1개 `(a)`는 `<key> = a`; `override-tensor`, `override-tensor-draft`, `spec-draft-override-tensor`는 `<key> = a,b`로 쉼표 결합; 그 외 2개 이상 리스트는 오류 종료 (`llama.cpp` INI가 중복 키를 덮어쓰기 때문) |

### 설정 예제

```scheme
;; $XDG_CONFIG_HOME/my-little-llama/config.scm
((version . 1)
 (binary . "llama-server")
 (hf-binary . "hf")
 (auto-update . #t)
 (ld-library-paths . ("$HOME/.local/lib"))

 (server
  (host . "0.0.0.0")
  (port . 8000)
  (timeout . 600)
  (metrics . #t)
  (no-webui . #t))

 (router
  (models-max . 1)
  (sleep-idle-seconds . 600))

 (defaults
  (device . "ROCm0,ROCm1")
  (split-mode . "layer")
  (tensor-split . "1,1")
  (fit . "off")
  (load-mode . "dio")
  (threads . 8)
  (parallel . 1)
  (n-gpu-layers . 999)
  (flash-attn . "on")
  (cache-ram . 4096)
  (jinja . #t))

 (models
  ;; 1) 단일 파일 + mmproj + MTP draft
  ("gemma-4-26b-a4b"
   (hf-repo . "unsloth/gemma-4-26B-A4B-it-GGUF")
   (hf-ref . "main")
   (model-file . "gemma-4-26B-A4B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-gemma-4-26B-A4B-it-Q8_0.gguf")
   (alias . "gemma-4-26b-a4b")
   (options
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (ubatch-size . 512)
    (cache-type-k . "f16")
    (cache-type-v . "f16")
    (ctx-size . 262144)
    (temp . 1.0) (top-p . 0.95) (top-k . 64)
    (min-p . 0.0) (repeat-penalty . 1.0)))

  ;; 2) defaults의 특정 옵션(cache-ram)을 #f로 해제 + MTP draft
  ("gemma-4-31b"
   (hf-repo . "unsloth/gemma-4-31B-it-GGUF")
   (model-file . "gemma-4-31B-it-UD-Q8_K_XL.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-gemma-4-31B-it-Q8_0.gguf")
   (alias . "gemma-4-31b")
   (options
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (ubatch-size . 512)
    (cache-type-k . "f16")
    (cache-type-v . "q8_0")
    (ctx-size . 262144)
    (cache-ram . #f)
    (temp . 1.0) (top-p . 0.95) (top-k . 64)
    (min-p . 0.0) (repeat-penalty . 1.0)))

  ;; 3) 분할 GGUF + MTP draft + 리스트 옵션(override-tensor)
  ("qwen4-35b-a3b"
   (hf-repo . "unsloth/Qwen4-35B-A3B-GGUF")
   (model-file . "Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf")
   (mmproj-file . "mmproj-F16.gguf")
   (model-draft-file . "MTP/mtp-Qwen4-35B-A3B-Q8_0.gguf")
   (alias . "qwen4-35b-a3b")
   (options
    (image-min-tokens . 1024)
    ;; Layer 2 Engram/PLE (~20.5B) CPU offload
    (override-tensor . ("per_layer_token_embd\\.weight=CPU"))
    ;; Multi-Token Prediction (MTP) speculative decoding
    (spec-type . "draft-mtp")
    (spec-draft-n-max . 2)
    (batch-size . 2048)
    (ubatch-size . 384)
    (flash-attn . "auto")
    (cache-type-k . "f16") (cache-type-v . "f16")
    (ctx-size . 131072)
    (temp . 1.0) (top-p . 0.95) (top-k . 20)
    (min-p . 0.0) (repeat-penalty . 1.0)
    (reasoning-format . "auto")))))
```

## 5. 사용법

### 서브커맨드

| 명령 | 설명 |
| --- | --- |
| `my-little-llama [OPTIONS] run <model> [-- <extra>...]` | 지정한 단일 모델로 `llama-server` 실행 |
| `my-little-llama [OPTIONS] <model> [-- <extra>...]` | `run <model>`의 단축 형태 |
| `my-little-llama [OPTIONS] router [-- <extra>...]` | `models.ini`를 생성한 뒤 `llama-server --models-preset` 모드로 실행 |
| `my-little-llama [OPTIONS] update [<model>]` | `hf` CLI로 특정 모델(생략 시 전체 모델)을 명시적으로 업데이트 (엄격 모드) |
| `my-little-llama [OPTIONS] render-preset` | 생성될 `models.ini` 내용을 표준 출력(또는 `--preset-out` 파일)으로 렌더링 |
| `my-little-llama [OPTIONS] render-systemd [-- <extra>...]` | Router Mode로 실행하는 `systemd --user` 유닛을 표준 출력(또는 `--unit-out` / `--install-unit` 파일)으로 생성 |
| `my-little-llama [OPTIONS] list` | 설정된 모델 목록과 현재 로컬 캐시 상태 출력 |
| `my-little-llama [OPTIONS] check` | 설정 파일, `HF_HOME/hub`, `ld-library-paths`, 모든 모델/`mmproj`/draft 파일 검증 |
| `my-little-llama help` | 도움말 출력 |

### 공통 옵션

| 옵션 | 설명 |
| --- | --- |
| `-c`, `--config PATH` | 사용할 `config.scm` 경로 지정 |
| `--no-mmproj` | `--mmproj` 플래그, `models.ini`의 `mmproj` 항목, `hf` 다운로드 시 `mmproj` 포함을 모두 제외 |
| `--no-draft` | `--model-draft` 플래그, `models.ini`의 `model-draft` 항목, `hf` 다운로드 시 draft/MTP 포함을 모두 제외 |
| `--no-update` | `run`/`router` 시작 전 `hf` 업데이트 시도를 건너뜀 (오프라인 실행) |
| `--dry-run` | 실제 파일 쓰기, `hf` 실행, `llama-server` `exec` 없이 실행 예정 명령과 프리셋을 출력 |
| `--preset-out PATH` | `router` / `render-preset`에서 생성할 `models.ini` 경로 지정 |
| `--unit-out PATH` | `render-systemd`로 생성할 유닛 파일 출력 경로 지정 (기본값: stdout) |
| `--install-unit` | `${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/my-little-llama.service`에 유닛 파일 생성 |
| `--host HOST` | `server.host` 오버라이드 |
| `--port PORT` | `server.port` 오버라이드 |
| `-h`, `--help` | 도움말 출력 후 종료 |
| `-- <extra>...` | `--` 뒤의 인자를 수정 없이 `llama-server` 끝부분에 그대로 전달 |

### 자주 쓰는 실행 예시

```bash
# 1. 환경 및 로컬 캐시 전체 검증
my-little-llama check
my-little-llama list

# 2. 실제 실행 전 커맨드라인 및 models.ini 미리보기
my-little-llama --dry-run gemma-4-26b-a4b
my-little-llama --dry-run router

# 3. 단일 모델 실행 (텍스트 전용 + 포트 변경 + 웹 UI 일시 활성화)
my-little-llama --no-mmproj --port 8001 qwen4-35b-a3b -- --webui

# 4. 오프라인 상태에서 업데이트 시도 없이 로컬 캐시로 바로 실행
my-little-llama --no-update gemma-4-31b

# 5. Router Mode 실행 (단일 포트에서 요청의 "model" 필드에 따라 자동 로드/언로드)
my-little-llama router

# 6. 서버 실행 없이 모델만 미리 최신 버전으로 업데이트
my-little-llama update
my-little-llama update qwen4-35b-a3b
```

Router Mode 실행 중에는 `llama-server`의 `/models`, `/models/load`, `/models/unload` 엔드포인트를 통해 모델 상태를 조회하거나 수동으로 로드/언로드할 수 있습니다.

### `systemd --user` 서비스로 실행하기

`render-systemd`는 Router Mode로 실행되는 `my-little-llama.service` 사용자 유닛을 생성합니다. `systemd --user`는 셸 프로파일을 읽지 않으므로 현재 환경의 `HF_HUB_CACHE` / `HF_HOME`, `PATH`, 그리고 `ld-library-paths`에서 참조하는 환경변수를 `Environment=` 줄로 함께 포함합니다:

```bash
# 표준 출력으로 유닛 내용 미리보기
my-little-llama render-systemd

# 영구 사용자 유닛 경로(${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/my-little-llama.service)에 설치
my-little-llama --install-unit render-systemd
systemctl --user daemon-reload
systemctl --user enable --now my-little-llama.service
journalctl --user -u my-little-llama.service -f

# 또는 런타임 전용 유닛으로 다른 사용자 유닛 경로에 직접 생성
my-little-llama --unit-out "$XDG_RUNTIME_DIR/systemd/user/my-little-llama.service" render-systemd
systemctl --user daemon-reload
systemctl --user start my-little-llama.service   # 또는: systemctl --user enable --runtime --now my-little-llama.service

# 선택: 로그아웃 후에도 서비스 유지
loginctl enable-linger "$USER"
```

## 6. Hugging Face 업데이트 및 로컬 캐시 해석 동작

### 1) `run` / `router`의 허용적(Best-Effort) 업데이트

`auto-update`가 `#t`이고 `--no-update`를 주지 않았을 때 다음 순서로 동작합니다.

1. `hf-binary`(기본값 `hf`)를 `PATH`에서 찾습니다.
   - **찾지 못한 경우**: `stderr`에 경고를 남기고 로컬 캐시 해석 단계로 넘어갑니다.
2. `hf download <hf-repo> --revision <hf-ref> --include ...`를 실행합니다.
   - **성공(exit `0`)**: 갱신된 스냅샷을 기준으로 실행합니다. 최초 실행 시 `$HF_HOME/hub`가 아직 없어도 이 단계에서 생성됩니다.
   - **실패(non-0 또는 시그널)**: `stderr`에 경고를 남기고 로컬 캐시로 폴백합니다.
3. 로컬 캐시(`$HF_HOME/hub`)에서도 모델, `mmproj`, 또는 draft 파일을 찾을 수 없으면 그때 exit `1`로 중단합니다.

> [!NOTE]
> `update [<model>]` 서브커맨드는 명시적 동기화 목적이므로 폴백하지 않고 `hf` 미설치(exit `127`)나 다운로드 실패(exit `1`) 시 즉시 non-0 종료합니다.

### 2) 멀티 샤드, `mmproj` 및 draft 자동 `--include`

`hf-include`를 별도로 지정하지 않으면 `model-file`, `mmproj-file`, `model-draft-file`로부터 다운로드 패턴을 자동 생성합니다.

- `Qwen4-35B-A3B-UD-Q8_K_XL-00001-of-00002.gguf`처럼 `-<번호>-of-<전체>.gguf` 형식이면 `Qwen4-35B-A3B-UD-Q8_K_XL-*-of-00002.gguf` 패턴으로 변환해 모든 분할 샤드를 함께 내려받습니다.
- 파일명에 `/`가 없으면 루트와 하위 디렉터리(`*/<패턴>`)를 모두 `--include`에 포함합니다.
- `--no-mmproj` 또는 `--no-draft`를 지정하면 각각 `mmproj` 또는 draft 패턴이 다운로드 대상에서 제외됩니다.

### 3) 스냅샷 파일 탐색 및 모호성 방지

1. `<hub-dir>/models--<org>--<repo>/refs/<hf-ref>`에서 리비전 해시 `<rev>`를 읽습니다(`<hub-dir>`는 `$HF_HUB_CACHE` 또는 `$HF_HOME/hub`). `hf-ref`가 40자리 커밋 SHA면 `snapshots/<hf-ref>`를 직접 사용합니다.
2. `snapshots/<rev>/<model-file>` 경로에 일반 파일(심볼릭 링크 대상 포함)이 바로 있으면 즉시 사용합니다.
3. 파일명만 적혀 있고 루트에 없으면 `snapshots/<rev>` 하위 디렉터리를 재귀 탐색합니다(실제 디렉터리만 따라가며 심볼릭 링크 루프 방지).
4. 하위 디렉터리에서 같은 이름의 파일이 2개 이상 발견되면 모호성 오류로 exit `1` 종료합니다. 이 경우 `config.scm`의 `model-file` 또는 `mmproj-file`에 `"UD-Q8_K_XL/..."`처럼 스냅샷 기준 상대 경로를 적어 해결할 수 있습니다.

## 7. 종료 코드

| 코드 | 의미 |
| --- | --- |
| `0` | 정상 완료 (`--help`, `help`, `list`, `check`, `render-preset`, `--dry-run`, `update` 성공 등) |
| `1` | 설정 오류, 필수 환경변수 누락(`HF_HOME` 등), 캐시/파일 누락·모호성, 엄격 `update` 실패 |
| `2` | CLI 인자 오류 (인자 없음, 잘못된 옵션, 잘못된 서브커맨드 인자 수) |
| `127` | 실행할 `llama-server` 또는 엄격 `update` 모드의 `hf` 바이너리를 찾지 못했거나 실행 권한이 없음 |
