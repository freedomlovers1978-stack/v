#!/usr/bin/env bash
# مختبر تعليمي: أدوات الفيديو مع نماذج Ollama. تداول وهمي فقط.
# التشغيل (Linux / macOS / WSL):  bash install.sh
# اختيار نموذج:  OLLAMA_MODEL=qwen3:8b bash install.sh
set -uo pipefail
LAB="${LAB:-$HOME/hedge-lab}"
HOST="${OLLAMA_URL:-http://localhost:11434}"
export PATH="$HOME/.local/bin:$PATH"
mkdir -p "$LAB/venvs" "$HOME/.local/bin"
OK=(); FAIL=()
step() { local name="$1"; shift; echo; echo "=== $name"; if "$@"; then OK+=("$name"); else FAIL+=("$name"); fi; }

for c in curl git; do command -v $c >/dev/null || { echo "ثبّت $c أولا (sudo apt install -y curl git)"; exit 1; }; done

# مثبّت Ollama يحتاج zstd
if ! command -v zstd >/dev/null && command -v apt-get >/dev/null; then
  SUDO=""; [ "$(id -u)" -ne 0 ] && SUDO=sudo
  $SUDO apt-get update -qq && $SUDO apt-get install -y -qq zstd >/dev/null
fi

install_uv() { command -v uv >/dev/null || curl -LsSf https://astral.sh/uv/install.sh | sh; }
step uv install_uv

# ---------- Ollama ----------
up() { curl -fs "$HOST/api/version" >/dev/null 2>&1; }
setup_ollama() {
  if ! up; then
    command -v ollama >/dev/null || curl -fsSL https://ollama.com/install.sh | sh || return 1
    OLLAMA_CONTEXT_LENGTH=65536 nohup ollama serve >"$LAB/ollama.log" 2>&1 &
    for _ in $(seq 30); do up && break; sleep 1; done
  fi
  up
}
step ollama setup_ollama

MODEL="${OLLAMA_MODEL:-}"
[ -z "$MODEL" ] && MODEL=$(curl -fs "$HOST/api/tags" 2>/dev/null | grep -o '"name":"[^"]*"' | grep -v embed | head -1 | cut -d'"' -f4)
MODEL="${MODEL:-qwen3:8b}"
get_model() {
  curl -fs "$HOST/api/show" -d "{\"model\":\"$MODEL\"}" >/dev/null 2>&1 && return 0
  curl -fsN "$HOST/api/pull" -d "{\"model\":\"$MODEL\"}" | tee "$LAB/pull.log" | grep -q '"status":"success"'
}
step "model $MODEL" get_model

# ---------- مكتبات بايثون، كل واحدة في بيئة مستقلة ----------
venv() { # name, import, packages...
  local n="$1" mod="$2"; shift 2
  [ -x "$LAB/venvs/$n/bin/python" ] || uv venv -q -p 3.12 "$LAB/venvs/$n" || return 1
  uv pip install -q -p "$LAB/venvs/$n/bin/python" "$@" || return 1
  "$LAB/venvs/$n/bin/python" -c "import $mod"
}
step OpenBB          venv openbb    openbb          openbb
step gs-quant        venv gsquant   gs_quant        gs-quant
step zipline         venv zipline   zipline         zipline-reloaded
step nautilus_trader venv nautilus  nautilus_trader nautilus_trader
step freqtrade       venv freqtrade freqtrade       freqtrade
step qlib            venv qlib      qlib            pyqlib

step ai-hedge-fund   uv tool install -q -p 3.12 aihf
step alpaca-mcp      uv tool install -q -p 3.12 alpaca-mcp-server

# ---------- TradingAgents ----------
ta() { command -v tradingagents >/dev/null || curl -fsSL https://tauric.ai/tradingagents/install.sh | sh; }
step TradingAgents ta
# سياق أكبر: الافتراضي 32 ألف لا يكفي TradingAgents
CFG="$HOME/.tauric/tradingagents/config.json"
[ -f "$CFG" ] || { mkdir -p "$(dirname "$CFG")"; echo '{"providers":{"openai-compatible":{"contextWindow":65536}},"sync":"off"}' > "$CFG"; }

# ---------- مهارة Jane Street ----------
skill() {
  local d="$LAB/agent_skills"
  [ -d "$d" ] || git clone -q --depth 1 https://github.com/janestreet/agent_skills "$d" || return 1
  for t in "$HOME/.claude/skills" "$HOME/.agents/skills"; do mkdir -p "$t" && cp -r "$d/socratic-tutor" "$t/" || return 1; done
}
step socratic-tutor skill

# ---------- Claude Code ----------
cc() { command -v claude >/dev/null || curl -fsSL https://claude.ai/install.sh | bash; }
step claude-code cc

# ---------- أوامر التشغيل ----------
cat > "$LAB/env.sh" <<ENV
export PATH="\$HOME/.local/bin:\$PATH"
export OLLAMA_MODEL="$MODEL"
export OLLAMA_URL="$HOST"
ENV

# Claude Code على نموذج Ollama
cat > "$HOME/.local/bin/lab-claude" <<'RUN'
#!/usr/bin/env bash
source "${LAB:-$HOME/hedge-lab}/env.sh"
ANTHROPIC_BASE_URL="$OLLAMA_URL" ANTHROPIC_AUTH_TOKEN=ollama ANTHROPIC_API_KEY="" exec claude --model "$OLLAMA_MODEL" "$@"
RUN
cat > "$HOME/.local/bin/lab-agents" <<'RUN'
#!/usr/bin/env bash
source "${LAB:-$HOME/hedge-lab}/env.sh"
TRADINGAGENTS_BASE_URL="$OLLAMA_URL/v1" TRADINGAGENTS_MODEL="$OLLAMA_MODEL" TRADINGAGENTS_SYNC=off exec tradingagents "$@"
RUN
# ai-hedge-fund لا يدعم Ollama مباشرة: نستخدم واجهة Ollama المتوافقة مع Anthropic
cat > "$HOME/.local/bin/lab-fund" <<'RUN'
#!/usr/bin/env bash
source "${LAB:-$HOME/hedge-lab}/env.sh"
HEDGE_FUND_LLM_MODEL="$OLLAMA_MODEL" ANTHROPIC_API_URL="$OLLAMA_URL" ANTHROPIC_BASE_URL="$OLLAMA_URL" ANTHROPIC_API_KEY=ollama exec aihf "$@"
RUN
# ربط Alpaca (حساب وهمي فقط)
cat > "$HOME/.local/bin/lab-alpaca" <<'RUN'
#!/usr/bin/env bash
export PATH="$HOME/.local/bin:$PATH"
read -rp "Alpaca PAPER API key: " K; read -rsp "Alpaca PAPER secret: " S; echo
claude mcp add alpaca --scope user -e ALPACA_API_KEY="$K" -e ALPACA_SECRET_KEY="$S" -e ALPACA_PAPER_TRADE=true -- alpaca-mcp-server
RUN
chmod +x "$HOME/.local/bin"/lab-*

# ---------- اختبار النموذج ----------
ask() { curl -fs "$HOST/v1/messages" -H 'content-type: application/json' -H 'x-api-key: ollama' -H 'anthropic-version: 2023-06-01' \
  -d "{\"model\":\"$MODEL\",\"max_tokens\":512,\"messages\":[{\"role\":\"user\",\"content\":\"Reply with OK\"}]}" | grep -q '"content"'; }
step "model answers" ask

echo; echo "نجح: ${OK[*]:-لا شيء}"; echo "فشل: ${FAIL[*]:-لا شيء}"
echo "الأوامر: lab-claude  lab-agents  lab-fund  lab-alpaca"
[ ${#FAIL[@]} -eq 0 ]
