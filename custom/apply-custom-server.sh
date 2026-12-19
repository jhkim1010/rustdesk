#!/usr/bin/env bash
# RustDesk 소스의 기본 서버 주소와 공개키를 내 서버 값으로 바꿉니다.
# GitHub Actions에서 checkout 직후에 실행됩니다 (inject-workflow-step.py 가 단계를 넣어 줌).
# 로컬에서 쓸 때: RENDEZVOUS_SERVER=1.2.3.4 RS_PUB_KEY=xxxx= bash custom/apply-custom-server.sh
set -euo pipefail

CONFIG="${CONFIG_RS:-libs/hbb_common/src/config.rs}"
: "${RENDEZVOUS_SERVER:?RENDEZVOUS_SERVER (서버 주소) Secret이 비어 있습니다}"
: "${RS_PUB_KEY:?RS_PUB_KEY (공개키) Secret이 비어 있습니다}"
# Secret에 실수로 들어간 공백·줄바꿈 제거
RENDEZVOUS_SERVER="$(printf '%s' "$RENDEZVOUS_SERVER" | tr -d '[:space:]')"
RS_PUB_KEY="$(printf '%s' "$RS_PUB_KEY" | tr -d '[:space:]')"

# 입력값 검사: 따옴표·공백 등 소스를 깨뜨릴 문자가 없어야 함
if ! [[ $RENDEZVOUS_SERVER =~ ^[A-Za-z0-9.:-]+$ ]]; then
  echo "RENDEZVOUS_SERVER 형식이 잘못됐습니다 (예: 203.0.113.10 또는 desk.example.com)" >&2; exit 1
fi
if ! [[ $RS_PUB_KEY =~ ^[A-Za-z0-9+/]{43}=$ ]]; then
  echo "RS_PUB_KEY 형식이 잘못됐습니다 (id_ed25519.pub 내용, 44자, = 로 끝남)" >&2; exit 1
fi
[[ -f $CONFIG ]] || { echo "$CONFIG 가 없습니다. submodules: recursive 로 checkout 했는지 확인하십시오." >&2; exit 1; }

grep -q '^pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[' "$CONFIG" \
  || { echo "config.rs 에서 RENDEZVOUS_SERVERS 줄을 찾지 못했습니다 (원본 구조가 바뀜)" >&2; exit 1; }
grep -q '^pub const RS_PUB_KEY: &str = "' "$CONFIG" \
  || { echo "config.rs 에서 RS_PUB_KEY 줄을 찾지 못했습니다 (원본 구조가 바뀜)" >&2; exit 1; }

perl -i.bak -pe '
  s/^(pub const RENDEZVOUS_SERVERS: &\[&str\] = &\[).*(\];)\s*$/$1"$ENV{RENDEZVOUS_SERVER}"$2\n/;
  s/^(pub const RS_PUB_KEY: &str = ").*(";)\s*$/$1$ENV{RS_PUB_KEY}$2\n/;
' "$CONFIG"
rm -f "$CONFIG.bak"

# 확인
grep -qF "pub const RENDEZVOUS_SERVERS: &[&str] = &[\"$RENDEZVOUS_SERVER\"];" "$CONFIG" \
  || { echo "서버 주소 교체 실패" >&2; exit 1; }
grep -qF "pub const RS_PUB_KEY: &str = \"$RS_PUB_KEY\";" "$CONFIG" \
  || { echo "공개키 교체 실패" >&2; exit 1; }
# 데스크톱 기본 보기 방식: 원본 크기(original) → 창에 맞춤(adaptive)
# 원본 줄:  keys::OPTION_VIEW_STYLE => self.get_string(key, "original", vec!["adaptive"]),
VIEW_OLD='keys::OPTION_VIEW_STYLE => self.get_string(key, "original", vec!["adaptive"]),'
VIEW_NEW='keys::OPTION_VIEW_STYLE => self.get_string(key, "adaptive", vec!["original"]),'
if grep -qF "$VIEW_OLD" "$CONFIG"; then
  VIEW_OLD="$VIEW_OLD" VIEW_NEW="$VIEW_NEW" perl -i.bak -pe 's/\Q$ENV{VIEW_OLD}\E/$ENV{VIEW_NEW}/' "$CONFIG"
  rm -f "$CONFIG.bak"
  grep -qF "$VIEW_OLD" "$CONFIG" && { echo "기본 보기 방식 교체 실패" >&2; exit 1; }
  echo "기본 보기 방식: adaptive (창에 맞춤)"
else
  echo "경고: 기본 보기 방식 줄을 찾지 못해 원래 값을 유지합니다 (빌드는 계속)" >&2
fi

echo "적용 완료: 서버=$RENDEZVOUS_SERVER"
grep -nE '^pub const (RENDEZVOUS_SERVERS|RS_PUB_KEY)' "$CONFIG"
